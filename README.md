# 🛡️ CyberCheck PRO — Security Center

![.NET](https://img.shields.io/badge/.NET-8.0-512BD4?style=for-the-badge&logo=dotnet&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-316192?style=for-the-badge&logo=postgresql&logoColor=white)
![JavaScript](https://img.shields.io/badge/JavaScript-F7DF1E?style=for-the-badge&logo=javascript&logoColor=black)
![Docker](https://img.shields.io/badge/Docker-2496ED?style=for-the-badge&logo=docker&logoColor=white)

Plataforma full-stack de **auditoria de segurança** para URLs e domínios. O CyberCheck PRO executa verificações reais, explica cada achado com evidência e impacto, salva o histórico e gera um **relatório PDF premium** com plano de correção priorizado.

**Site:** https://aws-security-analyzer.vercel.app  
**API:** https://aws-security-analyzer.onrender.com  
**Swagger:** https://aws-security-analyzer.onrender.com/swagger

> Use somente em sites próprios ou com autorização. A análise é externa e pontual; não substitui pentest, revisão de código nem auditoria interna.

## ✨ Funcionalidades

- Auditoria real de HTTPS, certificado SSL/TLS, cabeçalhos HTTP, DNS/SPF/DMARC, cookies, redirecionamentos, status HTTP e reputação.
- Score de segurança de 0 a 100 (`100 - notaRisco`), classificação e nível de risco.
- Dashboard em tempo real com KPIs, distribuição de riscos e evolução das auditorias.
- Histórico persistido em PostgreSQL, com busca e filtro por risco.
- Central de relatórios com módulos, recomendações por impacto, JSON e PDF premium.
- PDF gerado no back-end com nota grande, gráfico de impacto, tabela de achados, plano de ação, metodologia e limitações.
- Temas claro e escuro com imagem de fundo própria em cada tema.
- Proteção contra SSRF, rate limiting, CORS restrito e segredos fora do código.

## 🏗️ Arquitetura

```text
Navegador (Vercel)
  HTML + CSS + JavaScript + Chart.js
              |
              | HTTPS / JSON
              v
API C# ASP.NET Core 8 (Render + Docker)
  Auditoria | Score | PDF QuestPDF | Swagger
              |
              v
PostgreSQL (Neon)
  Histórico das auditorias
```

## 🔌 API

| Método | Rota | Uso |
|---|---|---|
| GET | `/health` | Saúde da API |
| POST | `/api/v1/Analises` | Criar auditoria |
| GET | `/api/v1/Analises?limite=50` | Listar histórico |
| GET | `/api/v1/Analises/{id}` | Detalhe da auditoria |
| GET | `/api/v1/Analises/{id}/pdf` | Baixar PDF premium |

Exemplo:

```json
{ "url": "https://www.google.com" }
```

## ▶️ Rodar localmente

Pré-requisitos: .NET 8 SDK, PostgreSQL e VS Code com Live Server.

```powershell
cd back-end\CyberCheckPro.Api
dotnet restore
dotnet build
dotnet test
dotnet run
```

Configure os segredos por variáveis de ambiente, nunca no GitHub:

```text
ConnectionStrings__DefaultConnection
JWT_KEY
VIRUSTOTAL_API_KEY (opcional)
```

Abra o front-end com Live Server a partir da pasta do projeto.

## 🧪 Testes

A suíte automatizada do back-end possui **41 testes** cobrindo regras de score, validações e serviços de auditoria.

```powershell
dotnet test back-end\CyberCheckPro.Api\CyberCheckPro.Api.csproj
```

## 📁 Estrutura

```text
CyberCheck-Security-Center/
├── back-end/
│   ├── CyberCheckPro.Api/     # API C# / ASP.NET Core 8
│   └── Dockerfile             # Deploy no Render
├── paginas/
│   ├── audit/                 # Auditoria
│   ├── dashboard/             # Dashboard em tempo real
│   ├── history/               # Histórico
│   ├── reports/               # Relatórios e PDF
│   ├── imagens/               # Temas claro e escuro
│   ├── styles-dark/
│   └── styles-light/
└── README.md
```

## 🚀 Deploy

- **Front-end:** Vercel
- **Back-end:** Render, Docker, Root Directory `back-end/`
- **Banco:** Neon PostgreSQL
- Migrations do Entity Framework aplicadas na inicialização da API.

## ⚠️ Limitações honestas

- Módulo ausente significa **não verificado**, nunca aprovado automaticamente.
- Reputação depende da configuração da chave do VirusTotal.
- O plano gratuito do Render pode dormir após inatividade; a primeira chamada pode demorar.
- A nota resume as verificações executadas e não prova que um site é invulnerável.

## 🛣️ Próximos passos

- Login e histórico por usuário em produção.
- Otimização das imagens de fundo em WebP real.
- Mais testes de integração da API.
- Alertas de expiração de certificado.

## 👨‍💻 Autor

**Danilo Rafael da Silva Costa** — Administração, MBA em Gestão de Projetos, Segurança Cibernética pela FIAP e Desenvolvimento de Software pela BYU-Pathway.

GitHub: https://github.com/danilocosta2223-boop
