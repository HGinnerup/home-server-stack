# Intent

A personal server that replaces cloud services with ones owned at home: passwords, code, files and photos, plus private VPN egress and backups.
It runs on a small, low-power machine (a Raspberry Pi) and is reached from my own devices over a private network.

- **Modular:** each capability is an independent module that can be added, removed or moved without touching the rest.
  Modules can also come from extensions kept in their own repos, so private ones stay out of the stack's repo.
- **Private by default:** only the private network reaches it; anything public is exposed on purpose, through one entry point.
- **Owned and recoverable data:** open formats on local disks, and versioned backups that leave the machine.
- **Readable by people and agents:** setup, operation and incidents are written down next to the code.

The details live in the design documents (`SPEC.md`, `README.md`, `agents/`).
