Repository secret helper scripts

These helpers use the GitHub CLI (`gh`) to add repository secrets. They prompt for values interactively and call `gh secret set` under the hood.

Requirements
- `gh` CLI installed and authenticated (`gh auth login`).
- You must have admin access to the repository to set secrets.

Bash
```bash
./.github/scripts/set-gh-secrets.sh
```

PowerShell
```powershell
.\.github\scripts\set-gh-secrets.ps1
```

Notes
- For non-interactive usage you can set environment variables with the secret names before running the bash script; it will use them when stdin is not a TTY.
- The scripts do not store secrets elsewhere; they call `gh secret set` which stores them in the GitHub repository secrets securely.
