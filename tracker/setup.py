"""Run using Python 3.11 from the project root."""
from pathlib import Path
import subprocess, sys, urllib.request, venv
root=Path(__file__).resolve().parents[1]
venv.EnvBuilder(with_pip=True).create(root/'.venv')
python=root/'.venv'/('Scripts/python.exe' if sys.platform=='win32' else 'bin/python')
(root/'.venv'/'.gdignore').touch()
subprocess.check_call([str(python),'-m','pip','install','-r',str(root/'tracker/requirements.txt')])
model=root/'tracker/face_landmarker.task'
if not model.exists():
    url='https://storage.googleapis.com/mediapipe-models/face_landmarker/face_landmarker/float16/1/face_landmarker.task'
    urllib.request.urlretrieve(url,model)
print('Ready. Start camera from Godot or run the tracker manually.')
