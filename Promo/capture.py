import time, signal, subprocess, sys
from pathlib import Path
device, app = sys.argv[1:]
out = Path('build/reel').resolve()
cmd = ['xcrun','simctl','io',device]
process = subprocess.Popen(cmd+['recordVideo','--codec=h264',str(out/'TakeRoom.mov')])
try:
    time.sleep(2)
    subprocess.run(['xcrun','simctl','launch',device,app],check=True)
    start = time.monotonic()
    for seconds in [3,6,9,13,19,24,28,32,39,44]:
        time.sleep(max(0,start+seconds-time.monotonic()))
        subprocess.run(cmd+['screenshot',str(out/f'take-{seconds}.png')],check=True)
finally:
    if process.poll() is None:
        process.send_signal(signal.SIGINT)
        process.wait(timeout=45)
for file in out.iterdir():
    print(file.name, file.stat().st_size)
assert (out/'TakeRoom.mov').stat().st_size > 200000
