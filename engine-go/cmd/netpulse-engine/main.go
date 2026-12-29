package main

import (
	"context"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"log/slog"
	"net"
	"net/http"
	"os"
	"os/signal"
	"path/filepath"
	"runtime"
	"sync"
	"syscall"
	"time"

	"netpulse/engine/internal/api"
	"netpulse/engine/internal/discovery"
	"netpulse/engine/internal/fingerprint"
	"netpulse/engine/internal/monitor"
	"netpulse/engine/internal/sidecar"
	"netpulse/engine/internal/storage"
)

var engineVersion = "1.0.1"

// EngineInfo returns minimal runtime metadata without fabricating network state.
func EngineInfo() string {
	return fmt.Sprintf("netpulse-engine goos=%s goarch=%s", runtime.GOOS, runtime.GOARCH)
}

func runConcurrentCheck() int {
	var (
		mu    sync.Mutex
		count int
		wg    sync.WaitGroup
	)
	for range 4 {
		wg.Add(1)
		go func() {
			defer wg.Done()
			mu.Lock()
			count++
			mu.Unlock()
		}()
	}
	wg.Wait()
	return count
}

func resolveOUIDBPath() string {
	if envPath := os.Getenv("NETPULSE_OUI_DB"); envPath != "" {
		if st, err := os.Stat(envPath); err == nil && !st.IsDir() {
			return envPath
		}
	}
	var candidates []string
	if exe, err := os.Executable(); err == nil {
		exeDir := filepath.Dir(exe)
		candidates = append(candidates,
			filepath.Join(exeDir, "ieee_prefixes.db"),
			filepath.Join(exeDir, "data", "ieee_prefixes.db"),
		)
	}
	candidates = append(candidates,
		filepath.Join("data", "ieee_prefixes.db"),
		filepath.Join("..", "data", "ieee_prefixes.db"),
	)
	for _, c := range candidates {
		if st, err := os.Stat(c); err == nil && !st.IsDir() {
			return c
		}
	}
	return ""
}

func defaultDBPath() (string, bool) {
	if base := os.Getenv("LOCALAPPDATA"); base != "" {
		return filepath.Join(base, "NetPulse", "netpulse.db"), false
	}
	if xdg := os.Getenv("XDG_DATA_HOME"); xdg != "" {
		return filepath.Join(xdg, "netpulse", "netpulse.db"), false
	}
	if home, err := os.UserHomeDir(); err == nil && home != "" {
		return filepath.Join(home, ".local", "share", "netpulse", "netpulse.db"), false
	}
	return filepath.Join(os.TempDir(), "netpulse", "netpulse.db"), true
}

func runSidecar(stdin io.Reader, stdout, stderr io.Writer) int {
	req, err := sidecar.ReadHandshake(stdin)
	if err != nil {
		logger := sidecar.NewJSONLogger(stderr, "engine")
		logger.Error("handshake failed", "event", "handshake_error", "error_code", "invalid_handshake", "err", err.Error())
		return 2
	}

	logger := sidecar.NewJSONLogger(stderr, "engine", req.Token)
	dbPath := req.DBPath
	if dbPath == "" {
		var usedTemp bool
		dbPath, usedTemp = defaultDBPath()
		if usedTemp {
			logger.Warn("user data directory environment variables unavailable; falling back to temporary directory for database",
				"event", "db_temp_fallback", "error_code", "temp_db_fallback")
		}
	}

	// Ensure the DB directory exists before creating the single-instance lock file.
	// Note: orphan shutdown is guaranteed by parent stdin EOF monitoring below
	// (self-assigning a Windows Job Object inside the child does not terminate on parent crash).
	if err := os.MkdirAll(filepath.Dir(dbPath), 0o700); err != nil {
		logger.Error("failed to create database directory", "event", "db_dir_error", "error_code", "db_dir_failed", "err", err.Error())
		return 1
	}

	lock, err := sidecar.AcquireInstanceLock(dbPath)
	if err != nil {
		code := "lock_error"
		if errors.Is(err, sidecar.ErrAlreadyRunning) {
			code = "already_running"
		}
		logger.Error("instance lock failed", "event", "lock_error", "error_code", code, "err", err.Error())
		return 3
	}
	defer func() { _ = lock.Release() }()

	initCtx, initCancel := context.WithTimeout(context.Background(), 45*time.Second)
	store, err := storage.Open(initCtx, dbPath, "")
	if err != nil {
		initCancel()
		logger.Error("sqlite open failed", "event", "db_open_error", "error_code", "db_open_failed", "err", err.Error())
		return 1
	}
	if _, err := store.Migrate(initCtx, nil); err != nil {
		initCancel()
		_ = store.Close()
		logger.Error("sqlite migration failed", "event", "db_migrate_error", "error_code", "db_migrate_failed", "err", err.Error())
		return 1
	}
	hmacKey, err := store.GetOrCreateHMACKey(initCtx)
	if err != nil {
		initCancel()
		_ = store.Close()
		logger.Error("failed to initialize per-installation HMAC key", "event", "hmac_key_error", "error_code", "hmac_key_failed", "err", err.Error())
		return 1
	}
	discovery.SetSSIDHMACKey(hmacKey)
	initCancel()
	defer func() { _ = store.Close() }()
	applyRetention(store, logger)

	mon := monitor.New(store)
	var ouiDB *fingerprint.OUIDatabase
	if ouiPath := resolveOUIDBPath(); ouiPath != "" {
		opened, oErr := fingerprint.OpenOUIDatabase(ouiPath)
		if oErr != nil {
			logger.Warn("failed to open OUI database; vendor lookup disabled", "event", "oui_db_error", "error_code", "oui_open_failed", "err", oErr.Error())
		} else {
			ouiDB = opened
			defer func() { _ = ouiDB.Close() }()
			meta := ouiDB.Metadata()
			logger.Info("loaded OUI database", "event", "oui_db_loaded", "error_code", "", "source", meta.Source, "mal_rows", meta.MALRows, "mam_rows", meta.MAMRows, "mas_rows", meta.MASRows)
		}
	} else {
		logger.Info("no runtime OUI database found; vendor lookup disabled", "event", "oui_db_missing", "error_code", "")
	}

	apiServer := api.NewServer(api.ServerConfig{
		EngineVersion: engineVersion,
		Store:         store,
		Monitor:       mon,
		Scanner:       api.DiscoveryScanner{},
		ToolsRunner:   api.DefaultToolsRunner{},
		OUIDB:         ouiDB,
		Logger:        logger,
	})

	ln, err := net.Listen("tcp4", "127.0.0.1:0")
	if err != nil {
		logger.Error("loopback listen failed", "event", "listen_error", "error_code", "listen_error", "err", err.Error())
		return 1
	}
	port := ln.Addr().(*net.TCPAddr).Port

	handler := api.NewLoopbackHandler(
		api.LoopbackConfig{
			BoundPort:     port,
			BearerToken:   req.Token,
			EngineVersion: engineVersion,
		},
		apiServer.Handler(),
	)
	srv := &http.Server{
		Handler:           handler,
		ReadHeaderTimeout: 5 * time.Second,
	}

	serveErr := make(chan error, 1)
	go func() {
		if err := srv.Serve(ln); err != nil && !errors.Is(err, http.ErrServerClosed) {
			serveErr <- err
		}
		close(serveErr)
	}()

	if err := sidecar.WriteReady(stdout, port, os.Getpid()); err != nil {
		logger.Error("failed to write ready message", "event", "ready_error", "error_code", "stdout_error", "err", err.Error())
		_ = srv.Close()
		return 1
	}
	logger.Info("sidecar ready", "event", "engine_ready", "error_code", "", "port", port, "lock", lock.Mechanism())

	stdinClosed := make(chan struct{})
	go func() {
		_, _ = io.Copy(io.Discard, stdin)
		close(stdinClosed)
	}()

	sigCh := make(chan os.Signal, 1)
	signal.Notify(sigCh, os.Interrupt, syscall.SIGTERM)
	defer signal.Stop(sigCh)

	select {
	case <-stdinClosed:
		logger.Info("stdin closed; shutting down", "event", "engine_shutdown", "error_code", "")
	case sig := <-sigCh:
		logger.Info("signal received; shutting down", "event", "engine_shutdown", "error_code", "", "signal", sig.String())
	case err := <-serveErr:
		logger.Error("http server failed", "event", "server_error", "error_code", "http_error", "err", err.Error())
		return 1
	}

	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()
	_ = srv.Shutdown(ctx)
	return 0
}

// applyRetention removes records past the default retention window once per start, before any
// client is connected. Backup files are kept. A failure is logged and retried on the next start.
func applyRetention(store *storage.Store, logger *slog.Logger) {
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	rep, err := store.Purge(ctx, time.Now().UTC(), storage.DefaultRetentionPolicy(), false)
	if err != nil {
		logger.Warn("automatic retention failed", "event", "retention_error", "error_code", "retention_failed", "err", err.Error())
		return
	}
	logger.Info("automatic retention applied", "event", "retention_applied", "error_code", "",
		"events", rep.DeletedEvents, "observations", rep.DeletedObservations, "scan_runs", rep.DeletedScanRuns,
		"camera_findings", rep.DeletedCameraFindings, "random_devices", rep.DeletedRandomDevices)
}

func runScanBasic(args []string, stdout, stderr io.Writer) int {
	fs := flag.NewFlagSet("scan-basic", flag.ContinueOnError)
	fs.SetOutput(stderr)
	workers := fs.Int("sendarp-workers", discovery.DefaultSendARPWorkers, "Bounded SendARP worker pool size (16-32)")
	allowSample := fs.Bool("safe-sample-large-subnet", true, "On subnets larger than /24, probe only neighbors/gateway and <=16 adjacent hosts")
	if err := fs.Parse(args); err != nil {
		return 2
	}

	report, err := discovery.RunBasicScan(discovery.ScanOptions{
		SendARPWorkers: *workers,
		AllowSampleCap: *allowSample,
	})
	if err != nil {
		logger := sidecar.NewJSONLogger(stderr, "engine")
		logger.Error("scan-basic failed", "event", "scan_error", "error_code", "scan_failed", "err", err.Error())
		return 1
	}

	enc := json.NewEncoder(stdout)
	enc.SetIndent("", "  ")
	if err := enc.Encode(report); err != nil {
		return 1
	}
	return 0
}

type advancedHost struct {
	discovery.DiscoveredHost
	Vendor *string `json:"vendor"`
}

type advancedScanReport struct {
	discovery.BasicScanReport
	Hosts            []advancedHost `json:"hosts"`
	OUISource        *string        `json:"oui_source"`
	OUIUpdatedAt     *string        `json:"oui_updated_at"`
	OUISHA256        *string        `json:"oui_sha256"`
	MulticastEnabled bool           `json:"multicast_enabled"`
	MDNSCount        int            `json:"mdns_count"`
	SSDPCount        int            `json:"ssdp_count"`
	ONVIFCount       int            `json:"onvif_count"`
	MulticastErrors  []string       `json:"multicast_errors,omitempty"`
}

func runScanAdvanced(args []string, stdout, stderr io.Writer) int {
	fs := flag.NewFlagSet("scan-advanced", flag.ContinueOnError)
	fs.SetOutput(stderr)
	workers := fs.Int("sendarp-workers", discovery.DefaultSendARPWorkers, "Bounded SendARP worker pool size (16-32)")
	allowSample := fs.Bool("safe-sample-large-subnet", true, "On subnets larger than /24, probe only neighbors/gateway and <=16 adjacent hosts")
	ouiDBPath := fs.String("oui-db", "", "Optional path to read-only IEEE OUI SQLite database")
	enableMcast := fs.Bool("enable-multicast", false, "Run bounded mDNS/SSDP/WS-Discovery multicast queries")
	mcastTimeout := fs.Duration("multicast-timeout", 3*time.Second, "Timeout for optional multicast queries")
	if err := fs.Parse(args); err != nil {
		return 2
	}

	logger := sidecar.NewJSONLogger(stderr, "engine")
	basic, err := discovery.RunBasicScan(discovery.ScanOptions{
		SendARPWorkers: *workers,
		AllowSampleCap: *allowSample,
	})
	if err != nil {
		logger.Error("scan-advanced base scan failed", "event", "scan_error", "error_code", "scan_failed", "err", err.Error())
		return 1
	}

	var ouiDB *fingerprint.OUIDatabase
	if *ouiDBPath != "" {
		ouiDB, err = fingerprint.OpenOUIDatabase(*ouiDBPath)
		if err != nil {
			logger.Error("failed to open OUI database", "event", "oui_error", "error_code", "oui_open_failed", "err", err.Error())
			return 1
		}
		defer func() { _ = ouiDB.Close() }()
	}

	advHosts := make([]advancedHost, 0, len(basic.Hosts))
	for _, h := range basic.Hosts {
		var vendorPtr *string
		if ouiDB != nil && h.MAC != nil && *h.MAC != "" {
			if v, ok := ouiDB.Lookup(*h.MAC); ok {
				vc := v
				vendorPtr = &vc
			}
		}
		advHosts = append(advHosts, advancedHost{
			DiscoveredHost: h,
			Vendor:         vendorPtr,
		})
	}

	rep := advancedScanReport{
		BasicScanReport:  basic,
		Hosts:            advHosts,
		MulticastEnabled: *enableMcast,
	}
	if ouiDB != nil {
		meta := ouiDB.Metadata()
		if meta.Source != "" {
			s := meta.Source
			rep.OUISource = &s
		}
		if meta.UpdatedAt != "" {
			u := meta.UpdatedAt
			rep.OUIUpdatedAt = &u
		}
		if meta.SHA256 != "" {
			h := meta.SHA256
			rep.OUISHA256 = &h
		}
	}

	if *enableMcast {
		ifaceName := ""
		if len(basic.ActiveAdapters) > 0 {
			ifaceName = basic.ActiveAdapters[0].FriendlyName
		}
		timeout := *mcastTimeout
		if timeout > 8*time.Second {
			timeout = 8 * time.Second
		}
		ctx, cancel := context.WithTimeout(context.Background(), timeout)
		defer cancel()

		if mdnsRes, err := discovery.BrowseMDNS(ctx, ifaceName, nil, timeout); err != nil {
			rep.MulticastErrors = append(rep.MulticastErrors, "mdns: "+err.Error())
		} else {
			rep.MDNSCount = len(mdnsRes)
		}
		if ssdpRes, err := discovery.DiscoverSSDP(ctx, ifaceName, timeout, ""); err != nil {
			rep.MulticastErrors = append(rep.MulticastErrors, "ssdp: "+err.Error())
		} else {
			rep.SSDPCount = len(ssdpRes)
		}
		if onvifRes, err := discovery.DiscoverONVIF(ctx, ifaceName, timeout, ""); err != nil {
			rep.MulticastErrors = append(rep.MulticastErrors, "onvif: "+err.Error())
		} else {
			rep.ONVIFCount = len(onvifRes)
		}
	}

	enc := json.NewEncoder(stdout)
	enc.SetIndent("", "  ")
	if err := enc.Encode(rep); err != nil {
		return 1
	}
	return 0
}

func main() {
	if err := sidecar.RejectTokenInArgs(os.Args[1:]); err != nil {
		logger := sidecar.NewJSONLogger(os.Stderr, "engine")
		logger.Error(err.Error(), "event", "cli_error", "error_code", "token_in_cli")
		os.Exit(2)
	}

	if len(os.Args) > 1 && os.Args[1] == "scan-basic" {
		os.Exit(runScanBasic(os.Args[2:], os.Stdout, os.Stderr))
	}
	if len(os.Args) > 1 && os.Args[1] == "scan-advanced" {
		os.Exit(runScanAdvanced(os.Args[2:], os.Stdout, os.Stderr))
	}

	fs := flag.NewFlagSet("netpulse-engine", flag.ExitOnError)
	sidecarMode := fs.Bool("sidecar", false, "Run in v1.0 loopback sidecar mode (stdin JSON handshake)")
	_ = fs.Parse(os.Args[1:])

	if *sidecarMode {
		os.Exit(runSidecar(os.Stdin, os.Stdout, os.Stderr))
	}
	fmt.Println(EngineInfo())
}
