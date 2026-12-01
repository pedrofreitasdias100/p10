param([switch]$SemBuild)
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
$dockerCmd = Get-Command docker -ErrorAction SilentlyContinue
if (-not $dockerCmd) {
    $dockerPath = 'C:\Program Files\Docker\Docker\resources\bin'
    if (Test-Path -LiteralPath (Join-Path $dockerPath 'docker.exe')) { $env:PATH = $dockerPath + ';' + $env:PATH }
}
if (-not (Get-Command docker -ErrorAction SilentlyContinue)) { throw 'Instale e abra o Docker Desktop.' }
docker info --format '{{.ServerVersion}}'
if ($LASTEXITCODE -ne 0) { throw 'O motor Docker não está ativo. Abra Docker Desktop e conclua a configuração do WSL.' }
if (-not (Test-Path -LiteralPath '.env')) {
    $bytes = New-Object byte[] 48
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    $rng.GetBytes($bytes)
    $jwt = [Convert]::ToBase64String($bytes)
    $rng.GetBytes($bytes)
    $password = [Convert]::ToBase64String($bytes).Substring(0,24)
    $rng.Dispose()
    @("JWT_SECRET=$jwt", 'APP_DEMO_ENABLED=true', 'DEMO_ADMIN_EMAIL=admin@clinica.local', "DEMO_ADMIN_PASSWORD=$password") | Set-Content -LiteralPath '.env' -Encoding ascii
    Write-Host 'Configuração criada. Credenciais de demonstração disponíveis no arquivo .env.'
}
docker compose config --quiet
if ($LASTEXITCODE -ne 0) { throw 'Configuração Compose inválida.' }
if (-not $SemBuild) {
    docker compose --parallel 2 build
    if ($LASTEXITCODE -ne 0) { throw 'A compilação das imagens falhou.' }
}
docker compose up -d --wait --wait-timeout 300
if ($LASTEXITCODE -ne 0) { throw 'Um serviço não ficou saudável. Consulte docker compose logs.' }
docker compose ps
Write-Host 'Gateway: http://localhost:8080 | Eureka: http://localhost:8761'
Write-Host 'Teste: python scripts/teste_integracao.py'
