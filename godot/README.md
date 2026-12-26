# Mallorca Climb — Godot 4 Android Spike

A standalone, code-driven Godot 4 prototype inside `godot/` featuring a sunlit Mallorca-inspired coastal cliff climb, pure GDScript steady-state cycling physics, procedural terrain conforming to a closed `Path3D` road loop, and a minimal broadcast-style Android HUD.

> Note: This repository's root directory holds an untouched Android Kotlin/Compose Gradle template. Open `godot/project.godot` directly in **Godot 4.3+** to run or export the Godot spike.

## Project Structure

- `project.godot` — Forward+ renderer on desktop, `mobile` renderer override on Android, landscape orientation.
- `export_presets.cfg` — Starter Android ARM64 export preset (`com.mallorcaclimb.spike`, no Gradle build or third-party plugins required).
- `scenes/main.tscn` — Minimal entry scene attaching `scripts/main.gd`.
- `scripts/main.gd` — Bootstrap wiring environment, course, physics, cyclist rig, chase camera, and HUD.
- `scripts/simulation/cycling_physics.gd` — Pure `RefCounted` cycling physics (`watts`, rider/bike mass, grade, `Crr`, `CdA`, drivetrain efficiency) with zero scene dependencies.
- `scripts/world/environment_builder.gd` — `WorldEnvironment` (ACES tonemapping, `ProceduralSkyMaterial`, warm coastal depth fog), low-angle `DirectionalLight3D` with soft shadows, and ocean plane at `y = 0`.
- `scripts/world/course_generator.gd` — ~1.2 km closed `Path3D`/`Curve3D` headland climb, procedural weathered asphalt ribbon, stone cliff markers (`MultiMeshInstance3D`), and conforming `FastNoiseLite` + `SurfaceTool` terrain.
- `scripts/rider/cyclist_rig.gd` — Code-built road bike + capsule rider rig with spinning spoked wheels, cadence motion, and cornering lean.
- `scripts/ui/broadcast_hud.gd` — Translucent dark slate `CanvasLayer` HUD with `HSlider` (`0–500 W`), speed (`km/h`), grade (`%`), power (`W`), and live `FPS` (`Engine.get_frames_per_second()`).

## Build APK Automatically via GitHub Actions

No local Godot install is required to get a testable Android APK:

1. Push this repository to GitHub (the workflow lives at `.github/workflows/build-godot-android.yml`).
2. Open the **Actions** tab on GitHub — the **Build Godot 4 Android APK** workflow runs automatically on pushes to `main`/`master` touching `godot/**`, on `v*` tags, or manually via **Run workflow**.
3. Once green, download `mallorca-climb-spike.apk` directly from the repo's **Releases** page (updated under the `latest-debug` release, or your pushed `v*` tag), or grab the zipped **`mallorca-climb-spike-apk`** artifact from the workflow run summary.

The workflow installs Godot 4.3-stable, its Android export templates (cached between runs), JDK 17, Android SDK 34, and generates a debug keystore automatically — zero repository secrets required. (If your org blocks default write tokens, enable **Settings → Actions → General → Workflow permissions → Read and write permissions**.)

## Manual Godot Editor Setup & Verification

### 1. Open and run on Desktop (Forward+)
1. Launch **Godot 4.3 or newer** and click **Import** → select `godot/project.godot`.
2. Wait for the initial class-cache and asset import to finish.
3. Press **F5** (Play Project).
- **Verify**: A sunlit coastal limestone cliff road appears above a calm blue-slate ocean with warm distant haze. The cyclist climbs smoothly at `200 W`. Dragging the **Target Power** slider between `0 W` and `500 W` changes speed smoothly, grade shifts as the rider loops around the headland, and the terrain never clips through the asphalt.

### 2. Install Godot Android Export Templates
1. In Godot Editor: **Editor → Manage Export Templates…**
2. Click **Download and Install** for your exact Godot 4.x version.
- **Verify**: Re-open **Project → Export…**, select the **Android** preset, and confirm there is no red warning banner saying export templates are missing.

### 3. Configure JDK 17 & Android SDK / NDK
1. Install **OpenJDK 17** (e.g., Temurin 17).
2. Install **Android Studio** (or standalone `cmdline-tools`) and via **SDK Manager** install:
   - `Android SDK Platform 34` (or latest matching Godot version)
   - `Android SDK Build-Tools 34.0.0` (or latest)
   - `Android SDK Platform-Tools` (`adb`)
   - `NDK (Side by side)` (matching Godot's recommended version)
   - `Android SDK Command-line Tools (latest)`
3. In Godot Editor: **Editor → Editor Settings… → Export → Android**, set:
   - **Java SDK Path** → path to your JDK 17 install
   - **Android SDK Path** → path to your Android SDK directory
- **Verify**: No validation errors appear at the bottom of the **Project → Export…** dialog when the **Android** preset is selected.

### 4. Generate or verify the Debug Keystore
Godot uses a standard debug keystore for testing APKs:
```bash
keytool -keyalg RSA -genkeypair -alias androiddebugkey \
  -keypass android -keystore ~/.android/debug.keystore \
  -storepass android -dname "CN=Android Debug,O=Android,C=US" \
  -validity 9999 -deststoretype pkcs12
```
In **Editor Settings → Export → Android**, point **Debug Keystore** to `~/.android/debug.keystore` (user `androiddebugkey`, pass `android`).
- **Verify**: Exporting **Project → Export… → Android → Export Project…** succeeds and writes `build/mallorca-climb-spike.apk`.

### 5. Deploy and verify on Android ARM64 (Mobile renderer)
1. Enable **Developer Options → USB Debugging** on an ARM64 Android phone and connect via USB.
2. Confirm `adb devices` lists your device as `device`.
3. Click Godot's **One-Click Deploy** Android icon in the top-right toolbar (or install the APK with `adb install -r build/mallorca-climb-spike.apk`).
- **Verify**:
  - App launches directly in landscape immersive mode using the **Mobile** renderer.
  - Translucent HUD cards stay clear of display cutouts/notches.
  - Scrubbing the `0–500 W` slider feels responsive with thumb input.
  - Monitor the top-right **FPS** readout and check shadows, coastal fog, and ocean shimmer remain smooth and natural.
