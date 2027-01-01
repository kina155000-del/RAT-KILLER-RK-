"""Run startup on every equipped item and externally terminate two live missions.

All files live in a fresh temporary profile, never the user's account.
Works with editor executable on Linux and an exported QA release on Windows.
"""
import argparse
import os
from pathlib import Path
import subprocess
import tempfile
import time

ITEMS = ("broom", "bat", "shock_baton", "pistol", "hammer", "shotgun",
         "net_launcher", "precision", "burst_repeater", "carbine",
         "cryo_projector", "pulse_launcher", "nova_launcher")

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--engine", required=True)
    parser.add_argument("--project", default=".")
    parser.add_argument("--exported", action="store_true")
    parser.add_argument("--quick", action="store_true")
    options = parser.parse_args()
    engine = str(Path(options.engine).resolve())
    project = str(Path(options.project).resolve())
    items = ("broom", "nova_launcher") if options.quick else ITEMS
    def invoke(profile, phase, item, cargo):
        env = dict(os.environ, RK_ISOLATED_TEST="1",
                   XDG_DATA_HOME=str(profile), APPDATA=str(profile),
                   RK_EXPECT_RELEASE="1" if options.exported else "0")
        argv = [engine, "--headless", "--fixed-fps", "60"]
        if not options.exported:
            argv += ["--path", project, "res://tests/forced_close_reopen.tscn"]
        logfile = profile / (phase + ".log")
        log = ""
        argv += ["--log-file", str(logfile), "--", phase, item, cargo]
        with subprocess.Popen(argv, cwd=project, env=env,
                              stdout=subprocess.DEVNULL,
                              stderr=subprocess.DEVNULL) as process:
            try:
                if phase == "crash":
                    end = time.monotonic() + 90
                    ready = False
                    while time.monotonic() < end and process.poll() is None:
                        files = list(profile.rglob("rk_crash_qa_ready.txt"))
                        if files and files[0].read_text() == "MID_MISSION":
                            ready = True
                            break
                        time.sleep(0.05)
                    if not ready:
                        raise RuntimeError("Mission never reached external kill marker")
                    process.kill()
                    process.wait(timeout=20)
                    assert process.returncode != 0, "Not abruptly killed"
                    print("PASS: external process kill", item, cargo, flush=True)
                else:
                    if process.wait(timeout=90) != 0:
                        raise RuntimeError("Godot phase failed: " + phase)
            finally:
                if process.poll() is None:
                    process.kill()
                    process.wait(timeout=10)
                if logfile.exists():
                    log = logfile.read_text(encoding="utf-8", errors="replace")
                    print(log, flush=True)
        assert "SCRIPT ERROR" not in log and "Parse Error" not in log and "FAIL:" not in log, log
        # Abrupt termination can discard buffered log lines in a Windows
        # release executable. The closed MID_MISSION marker is proof that
        # all in-game assertions ran before the OS killed that process.
        if phase in ("boot", "restart", "verify"):
            assert "RK LOBBY READY" in log, log

    with tempfile.TemporaryDirectory(prefix="rk_crash_qa_") as folder:
        temp = Path(folder)
        for item in items:
            # Each equipped asset is saved by one process, opened by another.
            profile = temp / item
            profile.mkdir()
            invoke(profile, "prepare", item, "empty")
            invoke(profile, "boot", item, "empty")
        for item, cargo in (("broom", "empty"), ("nova_launcher", "empty"),
                            ("broom", "cargo"), ("nova_launcher", "cargo")):
            profile = temp / (item + "_" + cargo)
            profile.mkdir()
            invoke(profile, "prepare", item, cargo)
            invoke(profile, "crash", item, cargo)
            invoke(profile, "restart", item, cargo)
            invoke(profile, "verify", item, cargo)
    print(f"RK FORCED CLOSE {len(items)}/{len(items)} STARTUPS AND 4/4 REAL PROCESS KILLS", flush=True)

if __name__ == "__main__":
    main()
