# QA Overlay: Mobile & Native Device Builds

Load when verifying iOS, Android, React Native, or other signed native builds.

## A device build is verified running, not installed

- Build the signed configuration the user will actually run.
- Verify the code signature and entitlements match what the target requires.
- Launch the app on the target device and confirm the process stays alive
  afterwards.

An install that crashed on launch once reached a user's phone reported as fine
because the launch check was blocked and "installed" stood in for it. Simulators
do not enforce signing or real device entitlements, so a passing simulator run
never stands in for a signed device check. If a real device cannot be launched
in this session, report the device check as NOT VERIFIED.
