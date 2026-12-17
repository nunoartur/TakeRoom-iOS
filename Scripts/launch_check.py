"""Record the normal app startup on the CI simulator, including the intro."""
import os
from pathlib import Path
import signal
import subprocess
import sys
import time

device, app = sys.argv[1:]
out = Path("build/screens").resolve()
sim = ["xcrun", "simctl"]
env = dict(os.environ, SIMCTL_CHILD_TAKEROOM_SCREEN="library")

def launch():
    subprocess.run(sim + ["launch", device, app], check=True, env=env)

def stop():
    subprocess.run(sim + ["terminate", device, app], check=True)

def screenshot(name):
    file = str(out / (name + ".png"))
    subprocess.run(sim + ["io", device, "screenshot", file], check=True)
    subprocess.run(["sips", "-Z", "900", file], check=True, stdout=subprocess.DEVNULL)

# Let first-boot system banners clear, then launch a fresh process.
launch()
time.sleep(12)
stop()
time.sleep(1)
movie = out / "startup.mov"
recorder = subprocess.Popen(sim + ["io", device, "recordVideo", "--codec=h264", str(movie)])
try:
    time.sleep(2)
    launch()
    time.sleep(1.55)
    screenshot("intro")
    time.sleep(3)
    screenshot("library")
    time.sleep(1)
finally:
    if recorder.poll() is None:
        recorder.send_signal(signal.SIGINT)
        recorder.wait(timeout=45)
stop()
assert movie.stat().st_size > 10000
assert (out / "intro.png").read_bytes() != (out / "library.png").read_bytes()
