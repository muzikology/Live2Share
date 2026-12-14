Param()
try {
    $repo = gh repo view --json nameWithOwner -q .nameWithOwner
} catch {
    Write-Error "Failed to detect repo. Ensure 'gh' CLI is installed and you are in the repo."
    exit 1
}

$secrets = @(
    'SMTP_HOST', 'SMTP_PORT', 'SMTP_USER', 'SMTP_PASS', 'FROM_EMAIL', 'TEST_SMTP_TO',
    'GCP_SA_KEY', 'GCP_PROJECT_ID', 'GCP_REGION', 'CLOUD_RUN_SERVICE',
    'STAGING_HOST', 'STAGING_USER', 'STAGING_PATH', 'STAGING_SSH_PRIVATE_KEY'
)

Write-Host "This script will add or update repository secrets in $repo using gh CLI.`nYou will be prompted for each secret; press Enter to skip.`n"

foreach ($name in $secrets) {
    $value = Read-Host -AsSecureString -Prompt "$name (leave blank to skip)"
    if ($value.Length -eq 0) {
        Write-Host "Skipping $name"
        continue
    }
    $plain = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($value))
    Write-Host "Setting secret $name..."
    $proc = Start-Process -FilePath gh -ArgumentList @('secret','set',$name,'--repo',$repo,'--body','-') -NoNewWindow -RedirectStandardInput 'pipe' -RedirectStandardOutput 'pipe' -PassThru
    $proc.StandardInput.Write($plain)
    $proc.StandardInput.Close()
    $out = $proc.StandardOutput.ReadToEnd()
    $proc.WaitForExit()
    Write-Host $out
}

Write-Host "Done. Verify secrets via: gh secret list --repo $repo"
