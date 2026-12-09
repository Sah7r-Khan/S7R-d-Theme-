<#
.SYNOPSIS
    OPTIONAL. Signs all S7R-d PowerShell scripts with a certificate that exists ONLY on this PC,
    so Windows PowerShell accepts them even under the AllSigned execution policy.

.DESCRIPTION
    Honest note: a certificate trusted by everybody needs a paid code-signing certificate. This tool creates a
    self-signed one ("S7R-d Local Code Signing"), trusts it for the CURRENT USER only and signs the scripts.
    Windows may show a one-time security prompt when the certificate is added to Trusted Root. Choose Yes.
    -Remove deletes the certificate again. If you edit a signed script, run this tool again.

.EXAMPLE
    .\Sign-S7RdScripts.ps1
    .\Sign-S7RdScripts.ps1 -Remove
#>
[CmdletBinding()]
param([switch]$Remove)

$subject = 'CN=S7R-d Local Code Signing'
function Find-Certs { Get-ChildItem Cert:\CurrentUser\My -CodeSigningCert -ErrorAction SilentlyContinue | Where-Object { $_.Subject -eq $subject } }

if ($Remove) {
    foreach ($store in 'My', 'TrustedPublisher', 'Root') {
        Get-ChildItem "Cert:\CurrentUser\$store" -ErrorAction SilentlyContinue | Where-Object { $_.Subject -eq $subject } | ForEach-Object {
            try { Remove-Item -LiteralPath $_.PSPath -Force } catch { }
        }
    }
    Write-Host 'S7R-d signing certificate removed. (Signed scripts stay signed but are no longer trusted.)' -ForegroundColor Green
    return
}

$cert = Find-Certs | Select-Object -First 1
if (-not $cert) {
    $cert = New-SelfSignedCertificate -Type CodeSigningCert -Subject $subject -CertStoreLocation Cert:\CurrentUser\My -NotAfter (Get-Date).AddYears(5) -KeyExportPolicy NonExportable
    Write-Host 'Certificate created.' -ForegroundColor Green
}
$cer = Join-Path $env:TEMP 's7rd-sign.cer'
[void](Export-Certificate -Cert $cert -FilePath $cer -Force)
foreach ($store in 'TrustedPublisher', 'Root') {
    try { [void](Import-Certificate -FilePath $cer -CertStoreLocation "Cert:\CurrentUser\$store") }
    catch { Write-Host "Could not add to $store (prompt declined?): $($_.Exception.Message)" -ForegroundColor Yellow }
}
Remove-Item -LiteralPath $cer -Force -ErrorAction SilentlyContinue

$root = $PSScriptRoot
$ok = 0; $bad = 0
foreach ($f in Get-ChildItem -LiteralPath $root -Filter '*.ps1' -Recurse -File) {
    $r = Set-AuthenticodeSignature -FilePath $f.FullName -Certificate $cert -HashAlgorithm SHA256
    if ($r.Status -eq 'Valid') { $ok++ } else { $bad++; Write-Host ("  {0}: {1}" -f $f.Name, $r.StatusMessage) -ForegroundColor Yellow }
}
Write-Host ("Signed {0} script(s). Problems: {1}." -f $ok, $bad) -ForegroundColor Green
