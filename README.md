# Dog Sandbox — MVP 0.1

Native Godot 4.4+ (GL Compatibility), desktop Windows/macOS source prototype. Inspired by the local MediaPipe/UDP approach in [Head Balance](https://github.com/kakakak241/it-g-project/tree/dev). Empty room, chase camera, live 3D portrait in the lower right, WASD tank movement, run, head and jaw control, bark and tongue toggle.

## Start
1. Install Godot 4.4 or newer standard editor (not .NET).
2. The original dog model is included at `assets/dachshund.glb`. A procedural fallback is used if it cannot be loaded.
3. Open project.godot in Godot and press F5. Keyboard works without Python.
4. For tracking install Python 3.11 (native architecture); run from repository root:
   - Windows: `py -3.11 tracker/setup.py`
   - macOS: `python3.11 tracker/setup.py`
5. In game choose camera index (0 usually) and Start camera. Alternatively launch the tracker manually: Windows `.venv\Scripts\python.exe tracker\face_tracker.py`; macOS `.venv/bin/python tracker/face_tracker.py`.
6. In the preview look straight and press C. Open mouth with tongue inside and press 1, hold until 24 frames collected; stick tongue out and press 2, hold until collected. Return focus to game; leave tracker window open. Grant camera and microphone permissions when prompted. Use headphones to prevent feedback.

## Controls
- W/S forward/back, A/D turn; Shift run.
- Head movement and jaw from camera; arrow keys head fallback when no face.
- B bark, hold T to extend tongue manually.
- Microphone loud onset triggers bark; it is an amplitude gate, NOT a trained bark classifier. Set --mic-threshold or --no-mic when running manually.
- Esc exits game; Stop terminates game-launched tracker.

## Technical notes
The supplied GLB has 31 bones, Head/Jaw, Idle/Walk/Trot/Run/Sit/Bark clips, tongue material but no dedicated tongue bone or morph target. Head pose is applied by SkeletonModifier3D after animation; the extra tongue geometry is attached to Head. Original animation names and axes must be checked in the editor. Portrait is a second camera in the same world, not a prerecorded image. Webcam uses MediaPipe transformation matrix plus jawOpen; binary tongue state uses a calibrated mouth-region color/texture heuristic, NOT a validated tongue detector. Local UDP port 17665. Raw frames/audio remain local; no storage.

## Status and platform caveats
Source candidate, not yet run in Godot or tested with actual cameras on Windows/macOS. Godot editor + external Python worker required for tracking; no standalone EXE/.app currently supplied. MediaPipe wheels must be available for native Python platform; Intel Mac compatibility is not verified. The dog model is included; synthesized bark is placeholder. See TEST_PLAN.md.

## Model credit
“Dachshund” by [vinish.dev](https://vinish.dev/free-3d-models/), licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The original GLB is included without modification.
