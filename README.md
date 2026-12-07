# LV Volume and Diastolic Filling from 3D Echo

MATLAB pipeline and interactive editor for measuring left ventricle (LV) volume across a cardiac cycle from 3D echo DICOMs, computing EF, peak ejection rate, and peak diastolic filling rate.

## Setup & How to Run

1. **Add the DICOM:** Put the `.dcm` file in `Datasets/` (this folder is gitignored, so copy DICOMs locally).
2. **Add dataset settings in `DatasetConfig.csv`** (at the project root):
   - `Dataset` — file name without `.dcm` (e.g., `p060_1a`).
   - `VolumesPerSecond` — volume rate in volumes/s (required).
   - `FirstFrame`, `LastFrame` — 1-based inclusive frame range for one cardiac cycle (leave blank to analyze all frames).
3. *(Optional)* **Add scanner reference volumes:** Place `MachineVolumes.csv` (columns `Frame,VolumeMilliliters`) in `Results/<dataset>/` to include a `Reference` curve on the volume plot and in the summary CSV.
4. **Launch the editor in MATLAB** (from the repo root with `addpath('Scripts')`, or from inside `Scripts/`):
   ```matlab
   editLeftVentricleOutlines('p060_1a')
   ```

## Using the Editor

### Brand-new datasets (no saved `baseline/` yet)
1. Click once on the **center of the LV** in the mid-depth popup image.
2. The editor opens at Frame 1 with a vertical placeholder axis, an **orange apex diamond** (Frame 1 only), and **4 blue hinge squares** (two per long-axis view).
3. Drag the **4 blue hinge squares** onto the mitral annulus on Frame 1 (they carry forward automatically to later untouched frames), and drag the **orange apex diamond** on Frame 1 to the LV apex (this aims the long axis from your apex through the midpoint of your Frame-1 hinges).
4. Step through the remaining frames (`←` / `→`) to adjust the blue hinge squares as needed. Moving hinges does **not** overwrite existing wall outlines — click **`Regenerate Outline`** if you want to re-run auto-segmentation on the current frame using the updated hinges.

### Editing LV outlines
Every short-axis plane (Planes 1–7) is constrained to a smooth ellipse:
- **Long-axis views (Views 1 & 2):** Drag any of the **yellow dots** along the LV wall to adjust that plane's ellipse.
- **Short-axis plane editor:** Click any **Plane 1–7** thumbnail along the bottom to open the zoomed plane editor with **8 yellow handles** (every 45°: 4 cardinal + 4 diagonal) to resize, shift, or tilt the ellipse.
  - **`Circle`** — moves all points on that plane into a circle centered on the long axis at their average radius.
  - **`Reset`** — resets that plane back to the computer auto-outline.

### Top bar & shortcuts
- **`< Prev` / `Next >`** or **`←` / `→`** keys — step between frames.
- **`Prev Frame Ghost`** (green dotted) / **`Next Frame Ghost`** (amber dotted) — overlay adjacent frames' outlines and hinges.
- **`Show Outline`** — hide/show the current frame's pink dotted outline to inspect the raw ultrasound underneath.
- **Version dropdown (Frame 1 only)** — switch starting point between `Computer baseline`, `Grace most recent`, and `Aurea most recent`.
- **`Regenerate Outline`** — re-runs auto-segmentation on the current frame with its current hinges.
- **`Reset Frame`** — resets all 7 planes on the current frame to the auto-outline.
- **`Save & Export`** — prompts to save under `grace` or `aurea`. Writes `.mat` and CSVs immediately first, then exports `LeftVentricleVolume.png` and `VolumeOverlays/` (PNGs + MP4). (On a brand-new dataset, it also saves the initial `baseline/LeftVentricleVolumeResults.mat`.)

## Results Structure (`Results/<dataset>/`)

```text
Results/<dataset>/
├── MachineVolumes.csv              # optional scanner reference (Frame,VolumeMilliliters)
├── baseline/                       # computer baseline
├── grace/                          # Grace's saved edits and exports
└── aurea/                          # Aurea's saved edits and exports
```

Each subfolder (`baseline/`, `grace/`, `aurea/`) contains:

| File | Contents |
|---|---|
| `LeftVentricleVolumeResults.mat` | Saved apex, axis direction, mitral hinges, manual plane edits, volumes, plane areas, and frame rate |
| `LeftVentricleVolumes.csv` | `Frame`, `TimeSeconds`, `VolumeMilliliters` |
| `LeftVentricleVolumeSummary.csv` | EDV, ESV, SV, EF, peak ejection rate, and peak filling rate (`Reference` and `Calculated Volume`) |
| `LeftVentricleVolume.png` | LV volume and 2-pt / 3-pt `dV/dt` curves |
| `VolumeOverlays/` | Per-frame overlay PNGs (`Frame01_VolumeOverlay.png`, ...) and `VolumeOverlay.mp4` |
