<#
.SYNOPSIS
Aligns, signs, and verifies a Mio release APK with an existing signing lineage.
.DESCRIPTION
Uses the legacy signer for Android 8 compatibility and rotates to the release
signer on Android 9 and later. Passwords are read by apksigner from the process
environment variables MIO_LEGACY_STOREPASS and MIO_RELEASE_STOREPASS. This script
does not create keystores or signing lineages and never overwrites an output APK.
.PARAMETER InputApk
Existing unsigned release APK. It must differ from OutputApk.
.PARAMETER OutputApk
New signed APK path in an existing directory. The path must not already exist.
.PARAMETER AndroidSdk
Android SDK directory. Defaults to the ANDROID_HOME environment variable.
.PARAMETER BuildToolsVersion
Installed Android build-tools version. Defaults to 36.0.0.
.PARAMETER LegacyKeystore
Existing keystore containing the identity used for the published v1.0 APK.
.PARAMETER LegacyAlias
Alias of the legacy signing key.
.PARAMETER ReleaseKeystore
Existing keystore containing the new release signing identity.
.PARAMETER ReleaseAlias
Alias of the new release signing key.
.PARAMETER LineagePath
Existing apksigner signing lineage from the legacy signer to the release signer.
.EXAMPLE
./scripts/Sign-Release.ps1 -InputApk 'C:/build/app-release-unsigned.apk' -OutputApk 'C:/dist/Mio-Monitor-2.0.0-ARM64.apk' -LegacyKeystore 'C:/private/legacy.p12' -LegacyAlias 'legacy' -ReleaseKeystore 'C:/private/release.p12' -ReleaseAlias 'release' -LineagePath 'C:/private/release.lineage'
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string] $InputApk,

    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string] $OutputApk,

    [string] $AndroidSdk = $env:ANDROID_HOME,

    [ValidateNotNullOrEmpty()]
    [string] $BuildToolsVersion = '36.0.0',

    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string] $LegacyKeystore,

    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string] $LegacyAlias,

    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string] $ReleaseKeystore,

    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string] $ReleaseAlias,

    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string] $LineagePath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false

function Resolve-ExistingFile {
    param([string] $Path, [string] $Description)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "$Description does not exist or is not a file: $Path"
    }
    $resolved = Resolve-Path -LiteralPath $Path
    if ($resolved.Provider.Name -ne 'FileSystem') {
        throw "$Description must be a filesystem path."
    }
    return $resolved.ProviderPath
}

function Invoke-AndroidTool {
    param(
        [string] $Tool,
        [string[]] $ToolArguments,
        [string] $Step
    )
    & $Tool @ToolArguments
    if ($LASTEXITCODE -ne 0) {
        throw "$Step failed with exit code $LASTEXITCODE."
    }
}

$inputPath = Resolve-ExistingFile $InputApk 'Input APK'
$legacyPath = Resolve-ExistingFile $LegacyKeystore 'Legacy keystore'
$releasePath = Resolve-ExistingFile $ReleaseKeystore 'Release keystore'
$lineageFile = Resolve-ExistingFile $LineagePath 'Signing lineage'
$outputPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputApk)
$outputPath = [System.IO.Path]::GetFullPath($outputPath)
if ([string]::Equals($inputPath, $outputPath, [System.StringComparison]::OrdinalIgnoreCase)) {
    throw 'InputApk and OutputApk must be different paths.'
}
if (Test-Path -LiteralPath $outputPath) {
    throw "OutputApk already exists; choose a new output path: $outputPath"
}
$outputDirectory = [System.IO.Path]::GetDirectoryName($outputPath)
if (-not (Test-Path -LiteralPath $outputDirectory -PathType Container)) {
    throw "The output directory must already exist: $outputDirectory"
}
if ([string]::IsNullOrWhiteSpace($AndroidSdk)) {
    throw 'Provide AndroidSdk or set ANDROID_HOME to an installed Android SDK.'
}
$buildToolsDirectory = Join-Path (Join-Path $AndroidSdk 'build-tools') $BuildToolsVersion
$zipalign = Resolve-ExistingFile (Join-Path $buildToolsDirectory 'zipalign.exe') 'zipalign'
$apksigner = Resolve-ExistingFile (Join-Path $buildToolsDirectory 'apksigner.bat') 'apksigner'
foreach ($variableName in @('MIO_LEGACY_STOREPASS', 'MIO_RELEASE_STOREPASS')) {
    if ([string]::IsNullOrEmpty([Environment]::GetEnvironmentVariable($variableName, 'Process'))) {
        throw "Required process environment variable is missing: $variableName"
    }
}

# Keep temporary files on the output volume, then publish with a no-overwrite move.
$temporaryDirectory = Join-Path $outputDirectory ('.mio-sign-' + [guid]::NewGuid().ToString('N'))
if (Test-Path -LiteralPath $temporaryDirectory) {
    throw 'The temporary signing directory unexpectedly already exists.'
}
$null = [System.IO.Directory]::CreateDirectory($temporaryDirectory)
$alignedApk = Join-Path $temporaryDirectory 'aligned.apk'
$signedApk = Join-Path $temporaryDirectory 'signed.apk'
try {
    Invoke-AndroidTool -Tool $zipalign -ToolArguments @(
        '-P', '16', '-f', '4', $inputPath, $alignedApk
    ) -Step 'APK alignment'

    Invoke-AndroidTool -Tool $apksigner -ToolArguments @(
        'sign',
        '--ks', $legacyPath,
        '--ks-key-alias', $LegacyAlias,
        '--ks-pass', 'env:MIO_LEGACY_STOREPASS',
        '--key-pass', 'env:MIO_LEGACY_STOREPASS',
        '--next-signer',
        '--ks', $releasePath,
        '--ks-key-alias', $ReleaseAlias,
        '--ks-pass', 'env:MIO_RELEASE_STOREPASS',
        '--key-pass', 'env:MIO_RELEASE_STOREPASS',
        '--lineage', $lineageFile,
        '--rotation-min-sdk-version', '28',
        '--v4-signing-enabled', 'false',
        '--out', $signedApk,
        $alignedApk
    ) -Step 'APK signing'

    Invoke-AndroidTool -Tool $zipalign -ToolArguments @(
        '-c', '-P', '16', '4', $signedApk
    ) -Step 'Signed APK alignment verification'
    Invoke-AndroidTool -Tool $apksigner -ToolArguments @(
        'verify', '--verbose', '--print-certs', $signedApk
    ) -Step 'APK signature verification'
    foreach ($sdkRange in @(@('26', '27'), @('28', '28'), @('33', '33'))) {
        Invoke-AndroidTool -Tool $apksigner -ToolArguments @(
            'verify', '--verbose', '--print-certs',
            '--min-sdk-version', $sdkRange[0],
            '--max-sdk-version', $sdkRange[1],
            $signedApk
        ) -Step ("APK signature verification for API {0}-{1}" -f $sdkRange[0], $sdkRange[1])
    }

    # File.Move without an overwrite flag also rejects a file created meanwhile.
    [System.IO.File]::Move($signedApk, $outputPath)
    $checksum = (Get-FileHash -LiteralPath $outputPath -Algorithm SHA256).Hash
    Write-Output "Signed APK: $outputPath"
    Write-Output "SHA256: $checksum"
} finally {
    # Delete only named files created by this invocation; never recurse.
    foreach ($temporaryFile in @($alignedApk, $signedApk)) {
        if (Test-Path -LiteralPath $temporaryFile -PathType Leaf) {
            Remove-Item -LiteralPath $temporaryFile -Force
        }
    }
    if (Test-Path -LiteralPath $temporaryDirectory -PathType Container) {
        try {
            [System.IO.Directory]::Delete($temporaryDirectory, $false)
        } catch {
            Write-Warning "Temporary directory was not empty or could not be removed: $temporaryDirectory"
        }
    }
}
