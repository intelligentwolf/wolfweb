# Signs WolfWeb Windows binaries and installer with Azure Artifact Signing.
# Ported from WolfViewer's .github/scripts/wolfviewer-sign-windows.ps1.
#
#   prepare      fetch signtool + the Artifact Signing dlib and write metadata.json
#   sign-bundle  sign every .exe and .dll in the bundle in ONE signtool call and verify
#                matching primary thumbprints (required by CEF bootstrap_win.cc CheckDllCodeSigning)
#   sign-files   sign the supplied PE files (e.g. Setup.exe) and verify Authenticode + timestamp

param(
    [Parameter(Mandatory)]
    [ValidateSet('prepare', 'sign-bundle', 'sign-files')]
    [string]$Stage,

    [string]$BundleDir = '',
    [string[]]$Files = @()
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

# Pinned tool packages from WolfViewer (inspected SHA-256 hashes).
$Packages = @(
    @{ Id = 'microsoft.windows.sdk.buildtools'; Version = '10.0.28000.2705'
       Sha256 = '8bfdfb6ca2633f531cf80b5fa22512ba61a394d7988f0970db83baadc67929ed' },
    @{ Id = 'microsoft.artifactsigning.client'; Version = '1.0.128'
       Sha256 = '74bd7d27e6ce1051409c38d9b46bc8df0400ecd643d51ffbf2ac00869061e40b' }
)

$Root     = Join-Path $env:RUNNER_TEMP 'artifact-signing'
$SignTool = Join-Path $Root 'microsoft.windows.sdk.buildtools\bin\10.0.28000.0\x64\signtool.exe'
$Dlib     = Join-Path $Root 'microsoft.artifactsigning.client\bin\x64\Azure.CodeSigning.Dlib.dll'
$Metadata = Join-Path $Root 'metadata.json'

function Get-Required([string]$Name) {
    $v = [Environment]::GetEnvironmentVariable($Name)
    if ([string]::IsNullOrWhiteSpace($v)) { throw "environment variable $Name is not set" }
    return $v
}

function Assert-Signed([string]$File) {
    $want = Get-Required 'SIGNING_SUBJECT_CN'
    $sig  = Get-AuthenticodeSignature -LiteralPath $File
    if ($sig.Status -ne 'Valid') { throw "$File signature is $($sig.Status): $($sig.StatusMessage)" }
    $cn = $sig.SignerCertificate.GetNameInfo(
        [System.Security.Cryptography.X509Certificates.X509NameType]::SimpleName, $false)
    if ($cn -ne $want) { throw "$File is signed by '$cn', expected '$want'" }
    if ($null -eq $sig.TimeStamperCertificate) { throw "$File has no timestamp" }
    Write-Host "signed OK: $File ($cn, thumbprint=$($sig.SignerCertificate.Thumbprint))"
    return $sig.SignerCertificate.Thumbprint
}

function Invoke-Sign([string[]]$Targets) {
    if ($Targets.Count -eq 0) { throw 'No files supplied to sign' }
    foreach ($f in $Targets) {
        if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { throw "cannot sign $f - it does not exist" }
    }
    foreach ($f in $SignTool, $Dlib, $Metadata) {
        if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { throw "missing $f - run -Stage prepare first" }
    }
    # Sign all files in a single signtool invocation so CEF bootstrap_win.cc sees the exact same
    # certificate and primary SHA-1 thumbprint on wolfweb.exe, wolfweb.dll, chrome_elf.dll, and libcef.dll.
    & $SignTool sign /v /debug /fd SHA256 /tr 'http://timestamp.acs.microsoft.com' /td SHA256 `
        /dlib $Dlib /dmdf $Metadata @Targets
    if ($LASTEXITCODE -ne 0) { throw "signtool exited with $LASTEXITCODE" }
}

switch ($Stage) {
    'prepare' {
        New-Item -ItemType Directory -Force -Path $Root | Out-Null
        foreach ($p in $Packages) {
            $zip = Join-Path $Root "$($p.Id).zip"
            $url = "https://api.nuget.org/v3-flatcontainer/$($p.Id)/$($p.Version)/$($p.Id).$($p.Version).nupkg"
            Invoke-WebRequest -Uri $url -OutFile $zip
            $got = (Get-FileHash -Algorithm SHA256 -LiteralPath $zip).Hash.ToLowerInvariant()
            if ($got -ne $p.Sha256) { throw "$($p.Id) $($p.Version) sha256 is $got, expected $($p.Sha256)" }
            Expand-Archive -LiteralPath $zip -DestinationPath (Join-Path $Root $p.Id) -Force
        }
        foreach ($f in $SignTool, $Dlib) {
            if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { throw "$f missing after extraction" }
        }

        # Allow AzureCliCredential (OIDC azure/login) and EnvironmentCredential (service principal secrets).
        [ordered]@{
            Endpoint               = Get-Required 'ARTIFACT_SIGNING_ENDPOINT'
            CodeSigningAccountName = Get-Required 'ARTIFACT_SIGNING_ACCOUNT'
            CertificateProfileName = Get-Required 'ARTIFACT_SIGNING_PROFILE'
            CorrelationId          = "$env:GITHUB_REPOSITORY run $env:GITHUB_RUN_ID attempt $env:GITHUB_RUN_ATTEMPT"
            ExcludeCredentials     = @(
                'ManagedIdentityCredential', 'WorkloadIdentityCredential', 'SharedTokenCacheCredential',
                'VisualStudioCredential', 'VisualStudioCodeCredential', 'AzurePowerShellCredential',
                'AzureDeveloperCliCredential', 'InteractiveBrowserCredential')
        } | ConvertTo-Json | Set-Content -LiteralPath $Metadata -Encoding utf8

        Write-Host "Artifact Signing tools and metadata prepared in $Root"
    }

    'sign-bundle' {
        if ([string]::IsNullOrWhiteSpace($BundleDir)) { throw 'Supply -BundleDir for -Stage sign-bundle' }
        if (-not (Test-Path -LiteralPath $BundleDir -PathType Container)) { throw "BundleDir not found: $BundleDir" }
        $bundleAbs = (Resolve-Path -LiteralPath $BundleDir).Path
        $required = @('wolfweb.exe', 'wolfweb.dll', 'chrome_elf.dll', 'libcef.dll')
        foreach ($name in $required) {
            $path = Join-Path $bundleAbs $name
            if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Required bundle binary missing: $path" }
        }
        $peFiles = @(Get-ChildItem -LiteralPath $bundleAbs -Recurse -File |
            Where-Object { $_.Extension -in @('.exe', '.dll') } |
            Sort-Object FullName |
            ForEach-Object { $_.FullName })
        Write-Host "Signing $($peFiles.Count) PE files in $bundleAbs in one batch..."
        Invoke-Sign $peFiles
        $thumbprints = @{}
        foreach ($f in $peFiles) {
            $tp = Assert-Signed $f
            $base = [System.IO.Path]::GetFileName($f).ToLowerInvariant()
            if ($base -in $required) {
                $thumbprints[$base] = $tp
            }
        }
        $unique = @($thumbprints.Values | Sort-Object -Unique)
        if ($unique.Count -ne 1) {
            $detail = ($thumbprints.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ', '
            throw "CEF signing thumbprint mismatch across core binaries: $detail"
        }
        Write-Host "Verified matching primary thumbprint ($($unique[0])) across all core CEF binaries."
    }

    'sign-files' {
        if ($Files.Count -eq 0) { throw 'No files supplied to -Stage sign-files' }
        Invoke-Sign $Files
        foreach ($f in $Files) {
            $null = Assert-Signed $f
        }
    }
}
