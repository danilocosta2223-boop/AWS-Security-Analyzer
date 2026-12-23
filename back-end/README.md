# CyberCheck PRO V2

Plataforma de análise de segurança de URLs e domínios, desenvolvida com C# e ASP.NET Core.

## Funcionalidades
- Validação de URL e proteção contra SSRF
- Verificação de HTTPS e certificado SSL/TLS
- Análise de cabeçalhos de segurança
- DNS SPF e DMARC
- Análise de cookies (Secure, HttpOnly e SameSite)
- Reputação do domínio via VirusTotal (chave opcional)
- Nota de risco explicável de 0 a 100
- Histórico salvo em PostgreSQL
- Cadastro e login com JWT e senha com hash PBKDF2
- Relatório em PDF
- Rate limit, CORS e logs

## Tecnologias
C#, ASP.NET Core, Entity Framework Core, PostgreSQL, Swagger, QuestPDF, DnsClient e xUnit.

## Como executar
1. Configure a conexão PostgreSQL na variável `ConnectionStrings__DefaultConnection`.
2. Opcional: configure `VIRUSTOTAL_API_KEY` e `JWT_KEY`.
3. Execute `dotnet ef database update --project CyberCheckPro.Api --startup-project CyberCheckPro.Api`.
4. Execute `dotnet run --project CyberCheckPro.Api`.
5. Abra `http://localhost:5234/swagger`.

## Testes
Execute `dotnet test`. O projeto possui 41 testes automatizados aprovados.

## Autor
Danilo Rafael da Silva Costa — Administração, MBA em Gestão de Projetos, Segurança Cibernética pela FIAP e Desenvolvimento de Software pela BYU-Pathway.
