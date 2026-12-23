$senha = Read-Host "Digite a senha nova do Postgres" -AsSecureString
$plain = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($senha))
$env:ConnectionStrings__DefaultConnection = "Host=localhost;Port=5432;Database=cybercheckpro;Username=postgres;Password=$plain"
Write-Host "Banco ligado neste terminal. Subindo API..."
dotnet run --project CyberCheckPro.Api
