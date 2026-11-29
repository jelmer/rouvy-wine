# ROUVY on Linux with Wine

## Quick start with the prebuilt image

From this checkout, run:

    ./run-rouvy.sh

Podman pulls the published image on the first run if it is missing locally.
The image includes ROUVY and patched Wine. If the default tag is unavailable,
you can use the image published from the main branch:

    ROUVY_IMAGE=ghcr.io/jelmer/rouvy:main ./run-rouvy.sh

### Host requirements

* Podman
* BlueZ on the host, with bluetoothd running
* For NVIDIA GPUs: `nvidia-container-toolkit` with CDI configured
  (`sudo nvidia-ctk cdi generate --output=/etc/cdi/nvidia.yaml`).
  Mesa-based GPUs are picked up via `/dev/dri` automatically.

The first run seeds the `rouvy-data` volume from the install baked into
the image. Later runs reuse the volume so your login and downloaded routes
survive image updates. The launcher connects the container to the host X
display, PulseAudio, the system D-Bus for BlueZ, and the GPU.

To refresh the default published image explicitly, run:

    podman pull ghcr.io/jelmer/rouvy

## Build the container locally (optional)

Build locally if you want to change the Wine patches or package a newer
ROUVY installer. The first build compiles the patched Wine modules into
`rouvy-wine-base` and takes most of the time. The second build uses that
base to download and install ROUVY into the final image.

From the repository root, run:

    git submodule update --init --depth 1 container/wine
    podman build -f container/Containerfile.wine-base \
        -t ghcr.io/jelmer/rouvy-wine-base .
    podman build -f container/Containerfile \
        -t ghcr.io/jelmer/rouvy .
    ./run-rouvy.sh

This tags the local image with the name the launcher uses by default.
Both image builds leave the existing `rouvy-data` volume in place.

### Picking up a new ROUVY installer

When ROUVY ships a new installer and nothing else has changed, only the
second image needs to be rebuilt. The download step is otherwise cached
and will keep serving the old installer, so force the layer to rerun:

    podman build --no-cache -f container/Containerfile \
        -t ghcr.io/jelmer/rouvy .

`--no-cache` rebuilds the layers in `container/Containerfile` using the
existing Wine base image.

### Picking up new Wine patches

Update the `container/wine` submodule, then rebuild both images in order:

    git submodule update --remote container/wine
    podman build -f container/Containerfile.wine-base \
        -t ghcr.io/jelmer/rouvy-wine-base .
    podman build -f container/Containerfile \
        -t ghcr.io/jelmer/rouvy .

When changing the Wine release, update the WineHQ package pins in
`container/Containerfile.wine-base` and use a matching Wine release in
`container/wine`. If the `rouvy-fixes` branch is still based on an older
release, rebase the patches onto the new release before rebuilding.

## Why patched Wine?

ROUVY uses a dnsapi fix to avoid a crash shortly after startup and
Bluetooth LE support to talk to trainers and sensors. The patches come
from the `rouvy-fixes` branch of the Wine submodule.
[Wine bug 60211](https://bugs.winehq.org/show_bug.cgi?id=60211)

## Status

Tested with a Wahoo KICKR: it is found, pairs as power meter, cadence
sensor and controllable trainer, and reports power. Heart rate monitors
and resistance control during a ride have not been verified yet.

Connecting can take 10 to 20 seconds if the signal is weak.
