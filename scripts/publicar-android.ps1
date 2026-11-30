[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^v\d+\.\d+\.\d+$')]
    [string]$Versao,
    [Parameter(Mandatory)]
    [string]$DiretorioSaida,
    [string]$Flutter = 'flutter',
    [switch]$Publicar
)

$ErrorActionPreference = 'Stop'
$repo = 'VitorGodoi12/Movimenta'
$raiz = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
Push-Location $raiz
try {
    $manifesto = Get-Content pubspec.yaml -Raw
    if ($manifesto -notmatch '(?m)^version:\s+(\d+\.\d+\.\d+)\+\d+\s*$' -or "v$($Matches[1])" -ne $Versao) {
        throw 'A versão informada deve corresponder ao pubspec.yaml.'
    }
    $numero = $Versao.Substring(1)
    if ((Get-Content lib/services/atualizacao_service.dart -Raw) -notmatch "const versaoMovimenta = '$([regex]::Escape($numero))';") {
        throw 'A versão exibida pelo aplicativo ainda não foi atualizada.'
    }
    $config = Get-Content android/app/google-services.json -Raw | ConvertFrom-Json
    if ($config.project_info.project_id -ne 'movimenta-b6350') {
        throw 'Configure o Firebase do Movimenta em android/app/google-services.json.'
    }
    $commit = (git rev-parse HEAD).Trim()
    if ($Publicar) {
        if (git status --porcelain) { throw 'Registre as alterações antes de publicar.' }
        $principal = (git ls-remote origin refs/heads/main) -split '\s+' | Select-Object -First 1
        if ($LASTEXITCODE -ne 0 -or $principal -ne $commit) {
            throw 'A revisão deve estar publicada na main.'
        }
    }
    & $Flutter test --no-pub
    if ($LASTEXITCODE -ne 0) { throw 'Os testes do Flutter falharam.' }
    $sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { $env:ANDROID_SDK_ROOT }
    if (!$sdk) { throw 'Configure ANDROID_HOME para verificar os APKs.' }
    $ferramentas = Get-ChildItem (Join-Path $sdk 'build-tools') -Directory |
        Sort-Object Name -Descending |
        Where-Object {
            (Test-Path (Join-Path $_.FullName 'apksigner.bat')) -and
            (Test-Path (Join-Path $_.FullName 'zipalign.exe')) -and
            (Test-Path (Join-Path $_.FullName 'aapt.exe'))
        } |
        Select-Object -First 1
    if (!$ferramentas) { throw 'Instale apksigner, zipalign e aapt no Android SDK.' }
    $assinador = Join-Path $ferramentas.FullName 'apksigner.bat'
    $alinhador = Join-Path $ferramentas.FullName 'zipalign.exe'
    $aapt = Join-Path $ferramentas.FullName 'aapt.exe'
    $origem = 'build/app/outputs/flutter-apk/app-release.apk'
    $pasta = New-Item -ItemType Directory -Path $DiretorioSaida -Force
    $pacotes = @(
        @{ Nome = "Movimenta-$numero-Android.apk"; Plataformas = 'android-arm,android-arm64,android-x64'; ArmOnly = 'false'; ABIs = @('armeabi-v7a', 'arm64-v8a', 'x86_64') },
        @{ Nome = "Movimenta-$numero-Android-ARM.apk"; Plataformas = 'android-arm,android-arm64'; ArmOnly = 'true'; ABIs = @('armeabi-v7a', 'arm64-v8a') }
    )
    foreach ($pacote in $pacotes) {
        $anterior = $env:ORG_GRADLE_PROJECT_movimentaArmOnly
        $env:ORG_GRADLE_PROJECT_movimentaArmOnly = $pacote.ArmOnly
        try {
            & $Flutter build apk --release --no-pub "--target-platform=$($pacote.Plataformas)" --dart-define=MOVIMENTA_FIREBASE=true --dart-define=MOVIMENTA_FIREBASE_SPARK=true
            if ($LASTEXITCODE -ne 0) { throw "Falha ao compilar $($pacote.Nome)." }
        } finally {
            $env:ORG_GRADLE_PROJECT_movimentaArmOnly = $anterior
        }
        $badging = & $aapt dump badging $origem
        if ($LASTEXITCODE -ne 0) { throw "Manifesto ilegível em $($pacote.Nome)." }
        $linhaAbis = $badging | Where-Object { $_ -like 'native-code:*' }
        $abis = [regex]::Matches(($linhaAbis -join ' '), "'([^']+)'") |
            ForEach-Object { $_.Groups[1].Value }
        if (Compare-Object -ReferenceObject $pacote.ABIs -DifferenceObject @($abis)) {
            throw "Arquiteturas incorretas em $($pacote.Nome)."
        }
        & $alinhador -c -P 16 4 $origem
        if ($LASTEXITCODE -ne 0) { throw "Alinhamento inválido em $($pacote.Nome)." }
        $cert = & $assinador verify --print-certs $origem
        if ($LASTEXITCODE -ne 0 -or ($cert -join ' ') -notmatch '9f9be4674187a772fbc1ac997ea6215cdb4809a8e7cf2f555cbc332baff058aa') {
            throw 'A assinatura difere da versão instalada pelos usuários.'
        }
        $pacote.Caminho = Join-Path $pasta.FullName $pacote.Nome
        Copy-Item -LiteralPath $origem -Destination $pacote.Caminho
        Write-Output $pacote.Caminho
    }
    if (!$Publicar) { return }

    $credencial = (@('protocol=https', 'host=github.com', "path=$repo.git", '', '') -join [char]10) | git credential fill
    $token = $credencial | Where-Object { $_.StartsWith('password=') } | Select-Object -First 1
    if (!$token) { throw 'Autorize o GitHub pelo Git Credential Manager.' }
    $headers = @{ Authorization = 'Bearer ' + $token.Substring(9); Accept = 'application/vnd.github+json'; 'X-GitHub-Api-Version' = '2022-11-28' }
    $api = "https://api.github.com/repos/$repo/releases"
    $rascunhos = @(Invoke-RestMethod "${api}?per_page=100" -Headers $headers)
    $existente = $rascunhos | Where-Object tag_name -eq $Versao | Select-Object -First 1
    if ($existente -and (!$existente.draft -or $existente.target_commitish -ne $commit)) {
        throw 'Esta versão já existe em outra revisão ou foi publicada.'
    }
    if ($existente) {
        $release = $existente
    } else {
        $dados = @{ tag_name = $Versao; target_commitish = $commit; name = "Movimenta $numero"; draft = $true; generate_release_notes = $true; body = 'Android 7.0 ou superior. Em celulares ARM de 32 ou 64 bits, baixe o APK menor Android-ARM.apk. Em caso de dúvida, use Android.apk.' } | ConvertTo-Json -Compress
        $release = Invoke-RestMethod $api -Method Post -Headers $headers -ContentType 'application/json; charset=utf-8' -Body $dados
    }
    foreach ($pacote in $pacotes) {
        $apk = $pacote.Caminho
        $nome = $pacote.Nome
        $hash = 'sha256:' + (Get-FileHash -LiteralPath $apk -Algorithm SHA256).Hash.ToLowerInvariant()
        $asset = $release.assets | Where-Object name -eq $nome | Select-Object -First 1
        if (!$asset) {
            $url = $release.upload_url.Split('{')[0] + '?name=' + $nome
            $asset = Invoke-RestMethod $url -Method Post -Headers $headers -ContentType 'application/vnd.android.package-archive' -InFile $apk
        }
        if ($asset.state -ne 'uploaded' -or $asset.size -ne (Get-Item -LiteralPath $apk).Length -or $asset.digest -ne $hash) {
            throw 'O arquivo anexado à release não confere com o APK gerado.'
        }
    }
    $publicada = Invoke-RestMethod "$api/$($release.id)" -Method Patch -Headers $headers -ContentType 'application/json' -Body '{"draft":false,"make_latest":"true"}'
    $publicada | Select-Object tag_name, draft, html_url
    $publicada.assets | Select-Object name, state, browser_download_url
} finally {
    Pop-Location
}
