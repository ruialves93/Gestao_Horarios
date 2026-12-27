param(
    [Parameter(Mandatory = $true)][ValidatePattern('^\d+\.\d+\.\d+$')][string]$Version,
    [Parameter(Mandatory = $true)][string]$NotesFile,
    [switch]$Publish
)
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath (Resolve-Path (Join-Path $PSScriptRoot '..'))
$repository = 'ruialves93/Gestao_Horarios'
$expectedSigner = '91893d1524ca9420ced1037b9beb87660328d05ee32a5deb056dfb49251a0cb9'
if (git status --porcelain) { throw 'Guarde as alterações num commit antes de publicar.' }
& flutter pub get --enforce-lockfile
if ($LASTEXITCODE -ne 0) { throw 'Falha ao validar as dependências.' }
& flutter test --no-pub
if ($LASTEXITCODE -ne 0) { throw 'Os testes falharam.' }
& flutter build apk --release --no-pub
if ($LASTEXITCODE -ne 0) { throw 'A compilação falhou.' }
& ./android/gradlew.bat -p android :app:testDebugUnitTest --console=plain
if ($LASTEXITCODE -ne 0) { throw 'Os testes Android de atualização falharam.' }
$sdk = if ($env:ANDROID_SDK_ROOT) { $env:ANDROID_SDK_ROOT } elseif ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { Join-Path $env:LOCALAPPDATA 'Android/Sdk' }
$buildTools = Get-ChildItem -LiteralPath (Join-Path $sdk 'build-tools') -Directory | Sort-Object Name -Descending | Select-Object -First 1
if (-not $buildTools) { throw 'Não foram encontradas ferramentas do Android.' }
$apk = (Resolve-Path 'build/app/outputs/flutter-apk/app-release.apk').Path
$badging = & (Join-Path $buildTools.FullName 'aapt.exe') dump badging $apk
if ($LASTEXITCODE -ne 0 -or $badging[0] -notmatch "name='com.ruibarata.gestao_horarios'.*versionName='$([regex]::Escape($Version))'") { throw 'Aplicação ou versão inesperada.' }
if ($badging -match 'application-debuggable') { throw 'Um APK de depuração não pode ser distribuído.' }
$certificates = & (Join-Path $buildTools.FullName 'apksigner.bat') verify --print-certs $apk
if ($LASTEXITCODE -ne 0) { throw 'A assinatura do APK não é válida.' }
$signers = @($certificates | Select-String 'certificate SHA-256 digest: ([a-f0-9]{64})' | ForEach-Object { $_.Matches[0].Groups[1].Value })
if ($signers.Count -ne 1 -or $signers[0] -ne $expectedSigner) { throw 'A chave mudou. Publicação recusada para proteger as atualizações e os dados.' }
$hash = (Get-FileHash -LiteralPath $apk -Algorithm SHA256).Hash.ToLowerInvariant()
$revision = git rev-parse HEAD
& gh release create "v$Version" $apk --repo $repository --target $revision --title "Versão $Version" --notes-file $NotesFile --draft
if ($LASTEXITCODE -ne 0) { throw 'Falha ao preparar a Release.' }
$releaseJson = & gh release view "v$Version" --repo $repository --json assets
if ($LASTEXITCODE -ne 0) { throw 'Falha ao verificar a Release carregada.' }
$asset = ($releaseJson | ConvertFrom-Json).assets | Where-Object name -eq 'app-release.apk'
if ($asset.state -ne 'uploaded' -or $asset.digest -ne "sha256:$hash") { throw 'O ficheiro carregado não corresponde ao APK validado. A Release permanece em rascunho.' }
if ($Publish) {
    & gh release edit "v$Version" --repo $repository --draft=false --latest
    if ($LASTEXITCODE -ne 0) { throw 'Não foi possível publicar a Release.' }
}
