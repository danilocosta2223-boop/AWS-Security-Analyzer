$senha=Read-Host "Digite a senha do Postgres" -AsSecureString
$plain=[Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($senha))
$env:ConnectionStrings__DefaultConnection="Host=localhost;Port=5432;Database=cybercheckpro;Username=postgres;Password=$plain"
dotnet ef migrations add LoginUsuario --project .\CyberCheckPro.Api --startup-project .\CyberCheckPro.Api
if($LASTEXITCODE -ne 0){throw "Migration falhou"}
dotnet ef database update --project .\CyberCheckPro.Api --startup-project .\CyberCheckPro.Api
if($LASTEXITCODE -ne 0){throw "Update falhou"}
Write-Host "Banco login atualizado" -ForegroundColor Green
