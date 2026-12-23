$ErrorActionPreference = "Stop"
$hba = "C:\Program Files\PostgreSQL\16\data\pg_hba.conf"
$backup = "$hba.bak-cybercheck"
Copy-Item $hba $backup -Force
Write-Host "Backup feito."
(Get-Content $hba) -replace 'scram-sha-256','trust' -replace 'md5','trust' | Set-Content $hba -Encoding ASCII
Write-Host "Acesso local temporario liberado."
Restart-Service postgresql-x64-16
Write-Host "Servico reiniciado."
Write-Host ""
Write-Host "AGORA E A HORA DE CRIAR SUA SENHA. Digite a senha nova duas vezes. Nao aparece na tela."
& "C:\Program Files\PostgreSQL\16\bin\psql.exe" -U postgres -h localhost -c "\password postgres"
Copy-Item $backup $hba -Force
Restart-Service postgresql-x64-16
Write-Host "Seguranca restaurada e servico reiniciado. Senha criada."
