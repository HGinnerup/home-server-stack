# Project spec

## Purpose
A personal server that replaces cloud services with ones owned at home: passwords, code, files and photos. It runs on a small, low-power machine and is reached from any personal device through a private network.

## Principles
- **Modular.** Each capability is an independent module, and modules don't depend on each other's internals. A host runs only the modules chosen for it, and one module can be added, removed or moved to another machine without touching the rest. Modules can also come from outside the project, as extensions with the same contract, so a host's own or private modules stay out of it.
- **Private by default.** Services are reachable only from the owner's private network (tailnet). Something is exposed publicly only on purpose, through one public entry point. Credentials and personal data are never public.
- **Owned data.** Data lives on local disks in open formats, readable without the stack running and, for the data drive, from other operating systems.
- **Recoverable.** Every module can say what it needs backed up, and how to take a consistent copy. Backups leave the machine, are versioned, and can't be erased from the source.
- **Fits small hardware.** It is designed for one ARM single-board computer. Heavy work (machine learning, CI builds) can move to a stronger machine.
- **Readable by people and agents.** Setup, operation and past incidents are written down next to the code, concisely, so either can run the system safely.
- **Configuration where it belongs.** A setting lives with the module that uses it. Only settings several modules share are defined once at the top.

## Capabilities
| Capability | Intent |
|---|---|
| Passwords | A self-hosted password vault for all devices and browsers. |
| Private egress | Any device on the private network can route its internet traffic through a VPN location without a VPN app. |
| Code | Private git hosting with reviews, protected branches and automated build/test. |
| Photos | Phones back up photos and videos automatically and can free local space, Google Photos style. |
| File sync | Folders kept in sync across chosen sets of devices, each device holding a full copy. |
| Backup | Encrypted, versioned copies of everything irreplaceable, on a second device. |
| Operations | Self-healing containers, one command to install, start, update and publish modules. |

## Access model
- **Private network first:** every UI is published on the tailnet under its own name with HTTPS.
- **Public:** only through the public proxy module, which sits behind its own VPN tunnel so the home address stays hidden. It reaches services over the private network like any other client, and the network policy allows it only the services meant to be public.
- **Modules share no internal network.** They find each other by name on the private network, so a module can move to another machine without reconfiguring the others.
- **Never public:** the password vault, container management, the backup UI.

## Data
- Bulk data and app state live on one external drive that stays readable from Windows (NTFS). Databases on it are a known risk, so they are always backed up as logical dumps rather than raw files.
- The OS disk holds only the OS and container runtime, and can be rebuilt from this repo.
- 3-2-1 intent: live data, a versioned backup on another device, and (later) an off-site copy.

## Non-goals
- High availability or multi-node orchestration (no Kubernetes or Swarm).
- Serving the public internet at scale.
- Replacing the commercial VPN for anonymity guarantees beyond what it provides.

## Constraints
- Raspberry Pi 5 with 4 GB RAM; the sum of enabled modules must fit.
- One external NTFS drive for data.
- Private Internet Access as the VPN provider; Tailscale as the private network.
