# Acceptance checks (not yet executed)
- Import GLB, inspect Skeleton3D Head/Jaw and animation names, check forward +Z orientation and tongue attachment.
- F5: empty room, dog visible, wall collision, W/S/A/D/Shift, chase stays behind and portrait shows the same live dog.
- B produces sound and Bark/jaw; T shows/hides tongue; arrow keys move head when tracker offline.
- On Windows and macOS independently: install Python worker, grant permissions, choose camera, calibrate C/1/2; head yaw/pitch/roll directions and mouth opening match player.
- Verify 20 tongue-out/20 tongue-in trials plus talking/smiling; record false positives and misses, repeat with different lighting. No accuracy claim before test.
- Bark in mic then speak/clap; document false triggers (threshold gate). Verify no repeated feedback with headphones and no mic gracefully.
- Disconnect camera or stop worker: neutral pose in <350 ms; keyboard fallback; exit frees worker.
