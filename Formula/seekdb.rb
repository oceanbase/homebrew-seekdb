class Seekdb < Formula
  desc "AI-Native Search Database - OceanBase seekdb"
  homepage "https://github.com/oceanbase/seekdb"
  url "https://mirrors.aliyun.com/oceanbase/community/stable/darwin/15/arm64/seekdb-1.4.1.0-20261125T064659Z-macos15-arm64.tar.gz"
  version "1.4.1.0"
  sha256 "5c7fa767bf932e854a0ff391e234c1670383d403cc3ae7ae11be6cc907817902"
  license "Apache-2.0"
  depends_on arch: :arm64
  depends_on macos: :sequoia

  def install
    # Homebrew may strip the archive's outer opt directory during staging.
    package = Pathname(Dir["**/bin/seekdb"].fetch(0)).dirname.parent
    bin.install package/"bin/seekdb"
    inreplace package/"etc/seekdb/seekdb.cnf", "/opt/seekdb/var/seekdb/data", (var/"seekdb/data").to_s
    (etc/"seekdb").install (package/"etc/seekdb").children
    libexec.install package/"libexec/seekdb"
    pkgshare.install (package/"share/seekdb").children

    # Create data directories
    (var/"seekdb").mkpath
    (var/"seekdb/data").mkpath
    (var/"seekdb/data/run").mkpath
    (var/"seekdb/data/log").mkpath

    # Install helper scripts
    (bin/"seekdb-start").write start_script
    (bin/"seekdb-stop").write stop_script
    (bin/"seekdb-status").write status_script
    (bin/"seekdb-cleanup").write cleanup_script

    chmod 0755, bin/"seekdb-start"
    chmod 0755, bin/"seekdb-stop"
    chmod 0755, bin/"seekdb-status"
    chmod 0755, bin/"seekdb-cleanup"
  end

  def post_install
    chmod 0755, bin/"seekdb"

    (var/"seekdb/run").mkpath
    (var/"seekdb/data").mkpath
  end

  def start_script
    <<~EOS
      #!/bin/bash

      SEEKDB_BIN="#{bin}/seekdb"
      SEEKDB_DATA_DIR="#{var}/seekdb/data"
      SEEKDB_PID_FILE="#{var}/seekdb/data/run/seekdb.pid"
      SEEKDB_LOG_FILE="#{var}/seekdb/data/log/seekdb.log"

      # check if already running
      if [[ -f "$SEEKDB_PID_FILE" ]] && kill -0 "$(cat "$SEEKDB_PID_FILE")" 2>/dev/null; then
        echo "seekdb is already running (PID: $(cat "$SEEKDB_PID_FILE"))"
        exit 1
      fi

      # ensure directories exist
      mkdir -p "$(dirname "$SEEKDB_PID_FILE")"
      mkdir -p "$(dirname "$SEEKDB_LOG_FILE")"
      mkdir -p "$SEEKDB_DATA_DIR"

      echo "Starting seekdb..."
      echo "Data directory: $SEEKDB_DATA_DIR"
      echo "PID file: $SEEKDB_PID_FILE"
      echo "Log file: $SEEKDB_LOG_FILE"

      # start seekdb
      "$SEEKDB_BIN" --nodaemon --base-dir="$SEEKDB_DATA_DIR" --parameter cpu_count=4 --parameter memory_budget=2G > "$SEEKDB_LOG_FILE" 2>&1 &

      # Loop to check startup status, wait up to 60 seconds
      MAX_WAIT=60
      WAITED=0
      echo "Waiting for seekdb to start..."

      while [[ $WAITED -lt $MAX_WAIT ]]; do
        if [[ -f "$SEEKDB_PID_FILE" ]]; then
          SEEKDB_PID=$(cat "$SEEKDB_PID_FILE")
          if [[ -n "$SEEKDB_PID" ]] && kill -0 "$SEEKDB_PID" 2>/dev/null; then
            echo "seekdb started successfully (PID: $SEEKDB_PID) in ${WAITED}s"
            echo -e "\\033[32mYou can connect via: mysql -h127.0.0.1 -uroot -P2881 -Doceanbase -A\\033[0m"
            exit 0
          fi
        fi
        sleep 1
        WAITED=$((WAITED + 1))
      done

      echo "Failed to start seekdb within ${MAX_WAIT}s"
      rm -f "$SEEKDB_PID_FILE"
      exit 1
    EOS
  end

  def stop_script
    <<~EOS
      #!/bin/bash

      SEEKDB_PID_FILE="#{var}/seekdb/data/run/seekdb.pid"

      if [[ ! -f "$SEEKDB_PID_FILE" ]]; then
        echo "seekdb is not running (no PID file found)"
        exit 0
      fi

      SEEKDB_PID=$(cat "$SEEKDB_PID_FILE")

      if ! kill -0 "$SEEKDB_PID" 2>/dev/null; then
        echo "seekdb is not running (stale PID file)"
        rm -f "$SEEKDB_PID_FILE"
        exit 0
      fi

      echo "Stopping seekdb (PID: $SEEKDB_PID)..."

      # force stop
      echo "Force stopping seekdb..."
      kill -KILL "$SEEKDB_PID" 2>/dev/null
      rm -f "$SEEKDB_PID_FILE"
      echo "seekdb force stopped"
    EOS
  end

  def status_script
    <<~EOS
      #!/bin/bash

      SEEKDB_PID_FILE="#{var}/seekdb/data/run/seekdb.pid"

      if [[ ! -f "$SEEKDB_PID_FILE" ]]; then
        echo "seekdb is not running"
        exit 1
      fi

      SEEKDB_PID=$(cat "$SEEKDB_PID_FILE")

      if kill -0 "$SEEKDB_PID" 2>/dev/null; then
        echo "seekdb is running (PID: $SEEKDB_PID)"

        # show more information
        echo "Data directory: #{var}/seekdb/data"
        echo "PID file: $SEEKDB_PID_FILE"
        echo "Log file: #{var}/seekdb/data/log/seekdb.log"

        # show process information
        ps -p "$SEEKDB_PID" -o pid,ppid,pcpu,pmem,etime,command
      else
        echo "seekdb is not running (stale PID file)"
        rm -f "$SEEKDB_PID_FILE"
        exit 1
      fi
    EOS
  end

  def cleanup_script
    <<~EOS
      #!/bin/bash

      echo "This will remove all seekdb configuration and data files."
      echo "Directories to be removed:"
      echo "  - #{etc}/seekdb"
      echo "  - #{var}/seekdb"
      echo ""
      read -p "Are you sure you want to continue? (y/N) " -n 1 -r
      echo ""

      if [[ $REPLY =~ ^[Yy]$ ]]; then
        # Stop seekdb if running
        if command -v seekdb-stop &> /dev/null; then
          seekdb-stop 2>/dev/null || true
        fi

        # Remove directories
        rm -rf "#{etc}/seekdb"
        rm -rf "#{var}/seekdb"

        echo "seekdb data and configuration have been removed."
        echo "You can now run: brew uninstall seekdb"
      else
        echo "Cleanup cancelled."
      fi
    EOS
  end

  def caveats
    <<~EOS
      seekdb has been installed successfully!
      Manual control commands(recommended):
        seekdb-start   # Start seekdb daemon
        seekdb-stop    # Stop seekdb daemon
        seekdb-status  # Check seekdb status
        seekdb-cleanup # Remove config and data directories
      Files and directories:
        Config: #{etc}/seekdb
        Data:   #{var}/seekdb/data
        PID:    #{var}/seekdb/data/run/seekdb.pid
        Log:    #{var}/seekdb/data/log/seekdb.log
        Share:  #{share}/seekdb
      Complete uninstall:
        seekdb-cleanup                       # Remove config and data directories
        brew uninstall seekdb                # Uninstall seekdb
      Note: If macOS blocks the application, allow it in System Preferences >
      Security & Privacy. First background startup may take ~10 seconds.
    EOS
  end

  test do
    system bin/"seekdb", "--version"
  end
end
