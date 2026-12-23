[CmdletBinding()]
param(
    [switch]$ExecutarMigrations,
    [switch]$PularCompilacao,
    [switch]$PularMigrations
)
 
$ErrorActionPreference = "Stop"
 
# No PowerShell 7.3+, permite verificar explicitamente o código de saída
# de processos nativos (dotnet) em vez de transformar stderr em exceção.
if ($PSVersionTable.PSVersion.Major -ge 7) {
    $PSNativeCommandUseErrorActionPreference = $false
}
 
if ($ExecutarMigrations -and $PularMigrations) {
    throw "Use -ExecutarMigrations ou -PularMigrations, não ambos."
}
 
$EfCoreVersion = "8.0.34"
$NpgsqlEfProviderVersion = "8.0.11"
$EfToolVersion = "8.0.34"
$TargetFramework = "net8.0"
 
function Invoke-DotNet {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string[]]$Argumentos,
 
        # Usado somente quando o script precisa interpretar a saída,
        # por exemplo para conferir a versão do dotnet-ef.
        [switch]$CapturarSaida
    )
 
    $dotnetCommand = Get-Command dotnet -CommandType Application -ErrorAction SilentlyContinue |
        Select-Object -First 1
 
    if ($null -eq $dotnetCommand) {
        throw "Executável 'dotnet' não encontrado no PATH. Instale o SDK do .NET 8 e abra um novo PowerShell."
    }
 
    $comando = 'dotnet ' + ($Argumentos -join ' ')
    Write-Host "> $comando" -ForegroundColor DarkGray
 
    $saida = @()
    $codigoSaida = $null
 
    try {
        # Captura stdout/stderr para preservar a mensagem original em caso de erro.
        # A confirmação do sucesso é sempre feita pelo código de saída do processo.
        $saida = @(& dotnet @Argumentos 2>&1)
        $codigoSaida = $LASTEXITCODE
    }
    catch {
        throw "Não foi possível iniciar '$comando'. Detalhes: $($_.Exception.Message)"
    }
 
    $linhasSaida = @($saida | ForEach-Object { $_.ToString() })
 
    if ($null -eq $codigoSaida -or $codigoSaida -lt 0) {
        $detalhes = $linhasSaida -join [Environment]::NewLine
        throw "Não foi possível confirmar o código de saída de '$comando'. Saída: $detalhes"
    }
 
    if ($codigoSaida -ne 0) {
        $detalhes = $linhasSaida -join [Environment]::NewLine
        throw "'$comando' falhou com código $codigoSaida. O script foi interrompido.`n$detalhes"
    }
 
    if ($CapturarSaida) {
        return ,$linhasSaida
    }
 
    foreach ($linha in $linhasSaida) {
        Write-Host $linha
    }
}
 
function Set-TargetFramework {
    param(
        [Parameter(Mandatory = $true)][string]$CaminhoProjeto,
        [Parameter(Mandatory = $true)][string]$Framework
    )
 
    if (!(Test-Path $CaminhoProjeto)) {
        throw "Projeto não encontrado: $CaminhoProjeto"
    }
 
    [xml]$xmlProjeto = Get-Content -Path $CaminhoProjeto -Raw
    $grupo = $xmlProjeto.SelectSingleNode('/Project/PropertyGroup')
 
    if ($null -eq $grupo) {
        $grupo = $xmlProjeto.CreateElement('PropertyGroup')
        [void]$xmlProjeto.Project.AppendChild($grupo)
    }
 
    $nosFrameworks = $xmlProjeto.SelectNodes('/Project/PropertyGroup/TargetFrameworks')
    foreach ($no in @($nosFrameworks)) {
        [void]$no.ParentNode.RemoveChild($no)
    }
 
    $noFramework = $xmlProjeto.SelectSingleNode('/Project/PropertyGroup/TargetFramework')
    if ($null -eq $noFramework) {
        $noFramework = $xmlProjeto.CreateElement('TargetFramework')
        [void]$grupo.AppendChild($noFramework)
    }
 
    $noFramework.InnerText = $Framework
    $xmlProjeto.Save((Resolve-Path $CaminhoProjeto).Path)
}
 
function Set-DesignPackagePrivateAssets {
    param([Parameter(Mandatory = $true)][string]$CaminhoProjeto)
 
    [xml]$xmlProjeto = Get-Content -Path $CaminhoProjeto -Raw
    $referencia = $xmlProjeto.SelectSingleNode("/Project/ItemGroup/PackageReference[@Include='Microsoft.EntityFrameworkCore.Design']")
 
    if ($null -ne $referencia) {
        $privateAssets = $referencia.SelectSingleNode('PrivateAssets')
        if ($null -eq $privateAssets) {
            $privateAssets = $xmlProjeto.CreateElement('PrivateAssets')
            [void]$referencia.AppendChild($privateAssets)
        }
        $privateAssets.InnerText = 'all'
 
        $includeAssets = $referencia.SelectSingleNode('IncludeAssets')
        if ($null -eq $includeAssets) {
            $includeAssets = $xmlProjeto.CreateElement('IncludeAssets')
            [void]$referencia.AppendChild($includeAssets)
        }
        $includeAssets.InnerText = 'runtime; build; native; contentfiles; analyzers; buildtransitive'
    }
 
    $xmlProjeto.Save((Resolve-Path $CaminhoProjeto).Path)
}
 
# 1. Entrar na pasta onde o script esta salvo (salve o script dentro de CyberCheckProV2).
if ($PSScriptRoot) { Set-Location $PSScriptRoot }
 
if (!(Get-Command dotnet -ErrorAction SilentlyContinue)) {
    throw ".NET SDK não encontrado. Instale o SDK do .NET antes de executar este script."
}
 
if (!(Test-Path "global.json")) {
    @'
{
  "sdk": {
    "version": "8.0.400",
    "rollForward": "latestFeature"
  }
}
'@ | Set-Content -Path "global.json" -Encoding UTF8
}
 
# 2. Solução e gitignore.
if (!(Test-Path "CyberCheckPro.sln") -and !(Test-Path "CyberCheckPro.slnx")) {
    Invoke-DotNet -Argumentos @("new", "sln", "-n", "CyberCheckPro")
}
if (!(Test-Path ".gitignore")) {
    Invoke-DotNet -Argumentos @("new", "gitignore")
}
 
# 3. Projetos. O framework é fixado novamente abaixo para também corrigir
# projetos que já existiam e foram criados por outra versão do SDK.
if (!(Test-Path "CyberCheckPro.Api/CyberCheckPro.Api.csproj")) {
    Invoke-DotNet -Argumentos @("new", "webapi", "-n", "CyberCheckPro.Api", "--use-controllers", "--framework", $TargetFramework)
}
if (!(Test-Path "CyberCheckPro.Tests/CyberCheckPro.Tests.csproj")) {
    Invoke-DotNet -Argumentos @("new", "xunit", "-n", "CyberCheckPro.Tests", "--framework", $TargetFramework)
}
 
Set-TargetFramework -CaminhoProjeto "CyberCheckPro.Api/CyberCheckPro.Api.csproj" -Framework $TargetFramework
Set-TargetFramework -CaminhoProjeto "CyberCheckPro.Tests/CyberCheckPro.Tests.csproj" -Framework $TargetFramework
Write-Host "TargetFramework fixado em $TargetFramework; EF Core $EfCoreVersion." -ForegroundColor Cyan
 
# 4. Solução e referência (idempotentes).
$solution = if (Test-Path "CyberCheckPro.slnx") { "CyberCheckPro.slnx" } else { "CyberCheckPro.sln" }
$solutionText = if (Test-Path $solution) { Get-Content $solution -Raw } else { "" }
if ($solutionText -notmatch 'CyberCheckPro\.Api\.csproj') {
    Invoke-DotNet -Argumentos @("sln", $solution, "add", "CyberCheckPro.Api/CyberCheckPro.Api.csproj")
}
if ($solutionText -notmatch 'CyberCheckPro\.Tests\.csproj') {
    Invoke-DotNet -Argumentos @("sln", $solution, "add", "CyberCheckPro.Tests/CyberCheckPro.Tests.csproj")
}
$testProject = Get-Content "CyberCheckPro.Tests/CyberCheckPro.Tests.csproj" -Raw
if ($testProject -notmatch 'CyberCheckPro\.Api\.csproj') {
    Invoke-DotNet -Argumentos @("add", "CyberCheckPro.Tests/CyberCheckPro.Tests.csproj", "reference", "CyberCheckPro.Api/CyberCheckPro.Api.csproj")
}
 
# 5. Pastas.
$pastas = "Controllers", "Services", "Domain", "Infrastructure", "Dtos", "Validators", "Middleware", "Migrations"
foreach ($pasta in $pastas) {
    New-Item -ItemType Directory -Force -Path "CyberCheckPro.Api/$pasta" | Out-Null
}
 
# 6. Dependências compatíveis com .NET 8 / EF Core 8.
Push-Location "CyberCheckPro.Api"
try {
    Invoke-DotNet -Argumentos @("add", "package", "Microsoft.EntityFrameworkCore", "--version", $EfCoreVersion)
    Invoke-DotNet -Argumentos @("add", "package", "Npgsql.EntityFrameworkCore.PostgreSQL", "--version", $NpgsqlEfProviderVersion)
    Invoke-DotNet -Argumentos @("add", "package", "Microsoft.EntityFrameworkCore.Design", "--version", $EfCoreVersion)
    Invoke-DotNet -Argumentos @("add", "package", "Swashbuckle.AspNetCore", "--version", "6.6.2")
    Invoke-DotNet -Argumentos @("add", "package", "QuestPDF", "--version", "2024.10.0")
 
    # Templates recentes podem adicionar OpenAPI de outra versão principal.
    # O projeto usa Swashbuckle e não depende desse pacote.
    $apiProjectText = Get-Content "CyberCheckPro.Api.csproj" -Raw
    if ($apiProjectText -match 'PackageReference Include="Microsoft\.AspNetCore\.OpenApi"') {
        Invoke-DotNet -Argumentos @("remove", "package", "Microsoft.AspNetCore.OpenApi")
    }
}
finally {
    Pop-Location
}
Set-DesignPackagePrivateAssets -CaminhoProjeto "CyberCheckPro.Api/CyberCheckPro.Api.csproj"
 
# 7. Domain/Analise.cs
@'
namespace CyberCheckPro.Api.Domain;
 
public class Analise
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public string Url { get; set; } = string.Empty;
    public int? StatusCodeHttp { get; set; }
    public long TempoRespostaMs { get; set; }
    public int NotaRisco { get; set; } // 0 a 100
    public string NivelRisco { get; set; } = string.Empty; // Baixo, Médio, Alto, Crítico
    public DateTime DataCriacao { get; set; } = DateTime.UtcNow;
    public List<ResultadoCategoria> Resultados { get; set; } = new();
}
 
public class ResultadoCategoria
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public string Categoria { get; set; } = string.Empty;
    public bool Passou { get; set; }
    public int ImpactoNota { get; set; }
    public string Detalhe { get; set; } = string.Empty;
    public Guid AnaliseId { get; set; }
}
'@ | Set-Content -Path "CyberCheckPro.Api/Domain/Analise.cs" -Encoding UTF8
 
# 8. Dtos/AnaliseDtos.cs
@'
namespace CyberCheckPro.Api.Dtos;
 
public record CriarAnaliseRequest(string Url);
 
public record ResultadoCategoriaDto(string Categoria, bool Passou, int ImpactoNota, string Detalhe);
 
public record AnaliseResponse(
    Guid Id,
    string Url,
    int? StatusCodeHttp,
    long TempoRespostaMs,
    int NotaRisco,
    string NivelRisco,
    DateTime DataCriacao,
    List<ResultadoCategoriaDto> Resultados
);
'@ | Set-Content -Path "CyberCheckPro.Api/Dtos/AnaliseDtos.cs" -Encoding UTF8
 
# 9. Validators/UrlSsrfValidator.cs
@'
using System.Net;
using System.Net.Sockets;
 
namespace CyberCheckPro.Api.Validators;
 
public static class UrlSsrfValidator
{
    public static bool EhUrlPermitida(string urlString, out Uri? uri, out string erro)
    {
        uri = null;
        erro = string.Empty;
 
        if (string.IsNullOrWhiteSpace(urlString) ||
            !Uri.TryCreate(urlString.Trim(), UriKind.Absolute, out var parsed) ||
            (parsed.Scheme != Uri.UriSchemeHttp && parsed.Scheme != Uri.UriSchemeHttps))
        {
            erro = "URL inválida. Utilize http:// ou https://.";
            return false;
        }
 
        if (!string.IsNullOrEmpty(parsed.UserInfo))
        {
            erro = "URLs com credenciais embutidas não são permitidas.";
            return false;
        }
 
        if (string.IsNullOrWhiteSpace(parsed.Host) ||
            parsed.Host.Equals("localhost", StringComparison.OrdinalIgnoreCase) ||
            parsed.Host.EndsWith(".localhost", StringComparison.OrdinalIgnoreCase) ||
            parsed.Host.Equals("local", StringComparison.OrdinalIgnoreCase))
        {
            erro = "Acesso a nomes locais bloqueado (proteção SSRF).";
            return false;
        }
 
        if (IPAddress.TryParse(parsed.Host, out var literalIp) && EhIpBloqueado(literalIp))
        {
            erro = "Acesso a endereço IP interno ou reservado bloqueado (proteção SSRF).";
            return false;
        }
 
        uri = parsed;
        return true;
    }
 
    // Bloqueia endereços não roteáveis globalmente, faixas especiais e mecanismos
    // de transição IPv6 que poderiam encapsular endereços IPv4 internos.
    public static bool EhIpBloqueado(IPAddress ip)
    {
        if (ip.IsIPv4MappedToIPv6)
            ip = ip.MapToIPv4();
 
        if (IPAddress.IsLoopback(ip) ||
            ip.Equals(IPAddress.Any) ||
            ip.Equals(IPAddress.IPv6Any) ||
            ip.Equals(IPAddress.IPv6None))
            return true;
 
        if (ip.AddressFamily == AddressFamily.InterNetwork)
        {
            var b = ip.GetAddressBytes();
            return b[0] == 0 ||                                      // 0.0.0.0/8
                   b[0] == 10 ||                                     // 10.0.0.0/8
                   (b[0] == 100 && b[1] >= 64 && b[1] <= 127) ||      // 100.64.0.0/10
                   b[0] == 127 ||                                    // 127.0.0.0/8
                   (b[0] == 169 && b[1] == 254) ||                   // link-local / metadata
                   (b[0] == 172 && b[1] >= 16 && b[1] <= 31) ||      // 172.16.0.0/12
                   (b[0] == 192 && b[1] == 0 && b[2] == 0) ||        // IETF protocol assignments
                   (b[0] == 192 && b[1] == 0 && b[2] == 2) ||        // TEST-NET-1
                   (b[0] == 192 && b[1] == 88 && b[2] == 99) ||      // 6to4 relay anycast (deprecated)
                   (b[0] == 192 && b[1] == 168) ||                   // private
                   (b[0] == 198 && (b[1] == 18 || b[1] == 19)) ||    // benchmarking
                   (b[0] == 198 && b[1] == 51 && b[2] == 100) ||     // TEST-NET-2
                   (b[0] == 203 && b[1] == 0 && b[2] == 113) ||      // TEST-NET-3
                   b[0] >= 224;                                      // multicast / reserved
        }
 
        if (ip.AddressFamily == AddressFamily.InterNetworkV6)
        {
            var b = ip.GetAddressBytes();
 
            bool in2000Slash3 = (b[0] & 0xE0) == 0x20;                // global-unicast envelope
            bool uniqueLocal = (b[0] & 0xFE) == 0xFC;                // fc00::/7
            bool documentation = b[0] == 0x20 && b[1] == 0x01 &&
                                 b[2] == 0x0D && b[3] == 0xB8;       // 2001:db8::/32
            bool ietfSpecial = b[0] == 0x20 && b[1] == 0x01 &&
                               (b[2] & 0xFE) == 0x00;                 // 2001::/23 (faixa de uso especial)
            bool teredo = b[0] == 0x20 && b[1] == 0x01 &&
                          b[2] == 0x00 && b[3] == 0x00;              // 2001:0000::/32
            bool benchmarking = b[0] == 0x20 && b[1] == 0x01 &&
                                b[2] == 0x00 && b[3] == 0x02;        // 2001:2::/48
            bool sixToFour = b[0] == 0x20 && b[1] == 0x02;            // 2002::/16
 
            return !in2000Slash3 ||
                   uniqueLocal ||
                   documentation ||
                   ietfSpecial ||
                   teredo ||
                   benchmarking ||
                   sixToFour ||
                   ip.IsIPv6LinkLocal ||
                   ip.IsIPv6SiteLocal ||
                   ip.IsIPv6Multicast;
        }
 
        // Família desconhecida: falha fechada.
        return true;
    }
 
    public static async Task<IPAddress[]> ResolverEValidarIpsAsync(string host, CancellationToken ct)
    {
        IPAddress[] ips;
 
        if (IPAddress.TryParse(host, out var literal))
        {
            ips = new[] { literal };
        }
        else
        {
            ips = await Dns.GetHostAddressesAsync(host, ct);
        }
 
        if (ips.Length == 0)
            throw new InvalidOperationException("Não foi possível resolver o domínio informado.");
 
        // Se qualquer resposta DNS for privada/reservada, rejeita o host inteiro.
        // Isso impede escolher uma resposta pública quando outra aponta para rede interna.
        if (ips.Any(EhIpBloqueado))
            throw new InvalidOperationException("O domínio resolveu para endereço interno ou reservado (proteção SSRF).");
 
        return ips;
    }
 
    // Mantido como auxiliar compatível com chamadas antigas.
    public static async Task<IPAddress> ResolverEValidarIpAsync(string host, CancellationToken ct)
    {
        var ips = await ResolverEValidarIpsAsync(host, ct);
        return ips[0];
    }
}
'@ | Set-Content -Path "CyberCheckPro.Api/Validators/UrlSsrfValidator.cs" -Encoding UTF8
 
 
# 10. Infrastructure/AppDbContext.cs
@'
using CyberCheckPro.Api.Domain;
using Microsoft.EntityFrameworkCore;
 
namespace CyberCheckPro.Api.Infrastructure;
 
public class AppDbContext : DbContext
{
    public AppDbContext(DbContextOptions<AppDbContext> options) : base(options) { }
 
    public DbSet<Analise> Analises => Set<Analise>();
    public DbSet<ResultadoCategoria> ResultadosCategoria => Set<ResultadoCategoria>();
 
    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        modelBuilder.Entity<Analise>(entity =>
        {
            entity.ToTable("analises", table =>
            {
                table.HasCheckConstraint("ck_analises_nota_risco", "nota_risco >= 0 AND nota_risco <= 100");
                table.HasCheckConstraint("ck_analises_tempo_resposta", "tempo_resposta_ms >= 0");
            });
            entity.HasKey(a => a.Id);
            entity.Property(a => a.Id).HasColumnName("id");
            entity.Property(a => a.Url).HasColumnName("url").IsRequired().HasMaxLength(2048);
            entity.Property(a => a.StatusCodeHttp).HasColumnName("status_code_http");
            entity.Property(a => a.TempoRespostaMs).HasColumnName("tempo_resposta_ms");
            entity.Property(a => a.NotaRisco).HasColumnName("nota_risco");
            entity.Property(a => a.NivelRisco).HasColumnName("nivel_risco").IsRequired().HasMaxLength(32);
            entity.Property(a => a.DataCriacao).HasColumnName("data_criacao").HasColumnType("timestamp with time zone");
            entity.HasIndex(a => a.DataCriacao).HasDatabaseName("ix_analises_data_criacao");
            entity.HasMany(a => a.Resultados)
                .WithOne()
                .HasForeignKey(r => r.AnaliseId)
                .OnDelete(DeleteBehavior.Cascade);
        });
 
        modelBuilder.Entity<ResultadoCategoria>(entity =>
        {
            entity.ToTable("resultados_categoria");
            entity.HasKey(r => r.Id);
            entity.Property(r => r.Id).HasColumnName("id");
            entity.Property(r => r.AnaliseId).HasColumnName("analise_id");
            entity.Property(r => r.Categoria).HasColumnName("categoria").IsRequired().HasMaxLength(100);
            entity.Property(r => r.Passou).HasColumnName("passou");
            entity.Property(r => r.ImpactoNota).HasColumnName("impacto_nota");
            entity.Property(r => r.Detalhe).HasColumnName("detalhe").IsRequired().HasMaxLength(500);
            entity.HasIndex(r => r.AnaliseId).HasDatabaseName("ix_resultados_categoria_analise_id");
        });
    }
}
'@ | Set-Content -Path "CyberCheckPro.Api/Infrastructure/AppDbContext.cs" -Encoding UTF8
 
# Factory usada pelo EF Tools para gerar migrations sem exigir banco disponível.
@'
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Design;
 
namespace CyberCheckPro.Api.Infrastructure;
 
public sealed class AppDbContextFactory : IDesignTimeDbContextFactory<AppDbContext>
{
    public AppDbContext CreateDbContext(string[] args)
    {
        // Para gerar migrations, o EF precisa da configuração do provider, mas não
        // abre conexão com o banco. O valor abaixo é apenas um fallback de design-time.
        // Para database update, o script exige a variável ConnectionStrings__DefaultConnection.
        var connectionString = Environment.GetEnvironmentVariable("ConnectionStrings__DefaultConnection")
            ?? "Host=localhost;Port=5432;Database=cybercheckpro;Username=postgres";
 
        var options = new DbContextOptionsBuilder<AppDbContext>()
            .UseNpgsql(connectionString)
            .Options;
 
        return new AppDbContext(options);
    }
}
'@ | Set-Content -Path "CyberCheckPro.Api/Infrastructure/AppDbContextFactory.cs" -Encoding UTF8
 
# 11. Services/AnaliseService.cs
@'
using System.Diagnostics;
using System.Net;
using System.Net.Http.Headers;
using System.Net.Sockets;
using CyberCheckPro.Api.Domain;
using CyberCheckPro.Api.Dtos;
using CyberCheckPro.Api.Infrastructure;
using CyberCheckPro.Api.Validators;
using Microsoft.EntityFrameworkCore;
 
namespace CyberCheckPro.Api.Services;
 
public class AnaliseService
{
    private const int MaxRedirects = 3;
    private readonly IHttpClientFactory _httpClientFactory;
    private readonly AppDbContext _dbContext;
    private readonly ILogger<AnaliseService> _logger;
 
    public AnaliseService(
        IHttpClientFactory httpClientFactory,
        AppDbContext dbContext,
        ILogger<AnaliseService> logger)
    {
        _httpClientFactory = httpClientFactory;
        _dbContext = dbContext;
        _logger = logger;
    }
 
    public async Task<(bool Sucesso, string Erro, AnaliseResponse? Dados)> ExecutarAnaliseAsync(string url, CancellationToken ct = default)
    {
        if (!UrlSsrfValidator.EhUrlPermitida(url, out var uriAtual, out var erroUrl) || uriAtual is null)
            return (false, erroUrl, null);
 
        var analise = new Analise { Url = uriAtual.ToString() };
        int pontuacaoRisco = 0;
 
        var stopwatch = Stopwatch.StartNew();
        try
        {
            var client = _httpClientFactory.CreateClient("ScannerClient");
            HttpResponseMessage? response = null;
            int saltos = 0;
 
            while (true)
            {
                response = await client.GetAsync(uriAtual, HttpCompletionOption.ResponseHeadersRead, ct);
 
                if (EhRedirect(response.StatusCode) && response.Headers.Location is not null)
                {
                    if (saltos >= MaxRedirects)
                    {
                        response.Dispose();
                        return (false, $"Limite de redirecionamentos excedido ({MaxRedirects}).", null);
                    }
 
                    var proximoUri = response.Headers.Location.IsAbsoluteUri
                        ? response.Headers.Location
                        : new Uri(uriAtual, response.Headers.Location);
 
                    response.Dispose();
 
                    if (!UrlSsrfValidator.EhUrlPermitida(proximoUri.ToString(), out var uriValidada, out var erroRedirect) || uriValidada is null)
                        return (false, $"Redirecionamento bloqueado: {erroRedirect}", null);
 
                    uriAtual = uriValidada;
                    saltos++;
                    continue;
                }
 
                break;
            }
 
            using (response)
            {
                stopwatch.Stop();
                analise.Url = uriAtual.ToString();
                analise.StatusCodeHttp = (int)response.StatusCode;
                analise.TempoRespostaMs = stopwatch.ElapsedMilliseconds;
 
                if (uriAtual.Scheme != Uri.UriSchemeHttps)
                {
                    pontuacaoRisco += 30;
                    analise.Resultados.Add(new ResultadoCategoria
                    {
                        Categoria = "HTTPS",
                        Passou = false,
                        ImpactoNota = 30,
                        Detalhe = "O site final não utiliza HTTPS."
                    });
                }
                else
                {
                    analise.Resultados.Add(new ResultadoCategoria
                    {
                        Categoria = "HTTPS",
                        Passou = true,
                        ImpactoNota = 0,
                        Detalhe = "Conexão encriptada com HTTPS ativa."
                    });
                }
 
                if (saltos > 0)
                {
                    analise.Resultados.Add(new ResultadoCategoria
                    {
                        Categoria = "Redirecionamentos",
                        Passou = true,
                        ImpactoNota = 0,
                        Detalhe = $"Redirecionado com segurança ({saltos} salto(s))."
                    });
                }
 
                if (!response.IsSuccessStatusCode)
                {
                    analise.Resultados.Add(new ResultadoCategoria
                    {
                        Categoria = "Status HTTP",
                        Passou = false,
                        ImpactoNota = 0,
                        Detalhe = $"O servidor respondeu com HTTP {(int)response.StatusCode} ({response.ReasonPhrase})."
                    });
                }
 
                var cabecalhos = new Dictionary<string, int>
                {
                    { "Strict-Transport-Security", 15 },
                    { "Content-Security-Policy", 20 },
                    { "X-Frame-Options", 10 },
                    { "X-Content-Type-Options", 10 },
                    { "Referrer-Policy", 5 }
                };
 
                foreach (var cabecalho in cabecalhos)
                {
                    bool presente = TemCabecalho(response.Headers, response.Content.Headers, cabecalho.Key);
                    if (!presente) pontuacaoRisco += cabecalho.Value;
 
                    analise.Resultados.Add(new ResultadoCategoria
                    {
                        Categoria = "Cabeçalhos",
                        Passou = presente,
                        ImpactoNota = presente ? 0 : cabecalho.Value,
                        Detalhe = presente
                            ? $"{cabecalho.Key} configurado."
                            : $"Ausência do cabeçalho {cabecalho.Key}."
                    });
                }
            }
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            stopwatch.Stop();
            _logger.LogInformation("Análise cancelada pelo cliente para {Host}", uriAtual.Host);
            return (false, "Análise cancelada pelo cliente.", null);
        }
        catch (TaskCanceledException)
        {
            stopwatch.Stop();
            _logger.LogWarning("Timeout ao analisar {Host}", uriAtual.Host);
            return (false, "O servidor de destino demorou muito para responder (timeout).", null);
        }
        catch (InvalidOperationException ex)
        {
            stopwatch.Stop();
            _logger.LogWarning(ex, "Bloqueio de segurança SSRF ao analisar {Host}", uriAtual.Host);
            return (false, "Destino bloqueado pela política de segurança (SSRF).", null);
        }
        catch (SocketException ex)
        {
            stopwatch.Stop();
            _logger.LogWarning(ex, "Falha de DNS ou conexão para {Host}", uriAtual.Host);
            return (false, "Não foi possível resolver ou conectar ao domínio informado.", null);
        }
        catch (HttpRequestException ex)
        {
            stopwatch.Stop();
            _logger.LogError(ex, "Erro HTTP ao analisar {Host}", uriAtual.Host);
            return (false, "Falha na comunicação HTTP com o destino.", null);
        }
 
        analise.NotaRisco = Math.Clamp(pontuacaoRisco, 0, 100);
        analise.NivelRisco = ClassificarRisco(analise.NotaRisco);
 
        _dbContext.Analises.Add(analise);
        await _dbContext.SaveChangesAsync(ct);
 
        return (true, string.Empty, MapearDto(analise));
    }
 
    public async Task<List<AnaliseResponse>> ListarHistoricoAsync(int limite = 50, CancellationToken ct = default)
    {
        var itens = await _dbContext.Analises
            .AsNoTracking()
            .Include(a => a.Resultados)
            .OrderByDescending(a => a.DataCriacao)
            .Take(Math.Clamp(limite, 1, 100))
            .ToListAsync(ct);
 
        return itens.Select(MapearDto).ToList();
    }
 
    public async Task<AnaliseResponse?> ObterPorIdAsync(Guid id, CancellationToken ct = default)
    {
        var analise = await _dbContext.Analises
            .AsNoTracking()
            .Include(a => a.Resultados)
            .FirstOrDefaultAsync(a => a.Id == id, ct);
 
        return analise is null ? null : MapearDto(analise);
    }
 
    private static bool EhRedirect(HttpStatusCode statusCode) =>
        statusCode is HttpStatusCode.MovedPermanently
            or HttpStatusCode.Found
            or HttpStatusCode.SeeOther
            or HttpStatusCode.TemporaryRedirect
            or HttpStatusCode.PermanentRedirect;
 
    private static AnaliseResponse MapearDto(Analise analise) => new(
        analise.Id,
        analise.Url,
        analise.StatusCodeHttp,
        analise.TempoRespostaMs,
        analise.NotaRisco,
        analise.NivelRisco,
        analise.DataCriacao,
        analise.Resultados.Select(r => new ResultadoCategoriaDto(r.Categoria, r.Passou, r.ImpactoNota, r.Detalhe)).ToList()
    );
 
    public static bool TemCabecalho(HttpResponseHeaders headers, HttpContentHeaders contentHeaders, string nome) =>
        headers.Contains(nome) || contentHeaders.Contains(nome);
 
    public static string ClassificarRisco(int nota) => nota switch
    {
        <= 20 => "Baixo",
        <= 50 => "Médio",
        <= 75 => "Alto",
        _ => "Crítico"
    };
}
'@ | Set-Content -Path "CyberCheckPro.Api/Services/AnaliseService.cs" -Encoding UTF8
 
# 12. Controllers/AnalisesController.cs
@'
using CyberCheckPro.Api.Dtos;
using CyberCheckPro.Api.Services;
using Microsoft.AspNetCore.Mvc;
 
namespace CyberCheckPro.Api.Controllers;
 
[ApiController]
[Route("api/v1/[controller]")]
public class AnalisesController : ControllerBase
{
    private readonly AnaliseService _analiseService;
 
    public AnalisesController(AnaliseService analiseService)
    {
        _analiseService = analiseService;
    }
 
    [HttpPost]
    public async Task<IActionResult> CriarAnalise([FromBody] CriarAnaliseRequest request, CancellationToken ct)
    {
        var (sucesso, erro, dados) = await _analiseService.ExecutarAnaliseAsync(request.Url, ct);
        if (!sucesso || dados is null)
            return BadRequest(new { erro });
 
        return CreatedAtAction(nameof(ObterPorId), new { id = dados.Id }, dados);
    }
 
    [HttpGet]
    public async Task<IActionResult> Listar([FromQuery] int limite = 50, CancellationToken ct = default)
    {
        var historico = await _analiseService.ListarHistoricoAsync(limite, ct);
        return Ok(historico);
    }
 
    [HttpGet("{id:guid}")]
    public async Task<IActionResult> ObterPorId(Guid id, CancellationToken ct)
    {
        var analise = await _analiseService.ObterPorIdAsync(id, ct);
        if (analise is null)
            return NotFound(new { erro = "Análise não encontrada." });
 
        return Ok(analise);
    }
}
'@ | Set-Content -Path "CyberCheckPro.Api/Controllers/AnalisesController.cs" -Encoding UTF8
 
# 13. Program.cs
@'
using System.Net;
using System.Net.Sockets;
using System.Threading.RateLimiting;
using CyberCheckPro.Api.Infrastructure;
using CyberCheckPro.Api.Services;
using CyberCheckPro.Api.Validators;
using Microsoft.AspNetCore.HttpOverrides;
using Microsoft.EntityFrameworkCore;
 
var builder = WebApplication.CreateBuilder(args);
 
builder.Services.AddControllers();
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen();
 
var connectionString = builder.Configuration.GetConnectionString("DefaultConnection");
if (string.IsNullOrWhiteSpace(connectionString))
{
    throw new InvalidOperationException(
        "ConnectionStrings:DefaultConnection não configurada. Defina ConnectionStrings__DefaultConnection.");
}
 
builder.Services.AddDbContext<AppDbContext>(options =>
    options.UseNpgsql(connectionString, npgsql =>
        npgsql.EnableRetryOnFailure(3, TimeSpan.FromSeconds(5), null)));
 
builder.Services.AddHttpClient("ScannerClient", client =>
{
    client.Timeout = TimeSpan.FromSeconds(15);
    client.DefaultRequestHeaders.UserAgent.ParseAdd("CyberCheckPro/2.0");
})
.ConfigurePrimaryHttpMessageHandler(() => new SocketsHttpHandler
{
    AllowAutoRedirect = false,
    UseProxy = false,
    PooledConnectionLifetime = TimeSpan.FromMinutes(2),
    ConnectTimeout = TimeSpan.FromSeconds(8),
    MaxResponseHeadersLength = 32,
    ConnectCallback = async (context, cancellationToken) =>
    {
        // A resolução e a validação acontecem no momento de cada conexão.
        // O socket conecta diretamente ao IP validado, sem uma segunda consulta DNS.
        var ips = await UrlSsrfValidator.ResolverEValidarIpsAsync(
            context.DnsEndPoint.Host, cancellationToken);
 
        Exception? ultimoErro = null;
        foreach (var ip in ips)
        {
            var socket = new Socket(ip.AddressFamily, SocketType.Stream, ProtocolType.Tcp)
            {
                NoDelay = true
            };
 
            try
            {
                await socket.ConnectAsync(
                    new IPEndPoint(ip, context.DnsEndPoint.Port), cancellationToken);
                return new NetworkStream(socket, ownsSocket: true);
            }
            catch (Exception ex) when (ex is SocketException or OperationCanceledException)
            {
                socket.Dispose();
                ultimoErro = ex;
                if (ex is OperationCanceledException)
                    throw;
            }
        }
 
        throw new HttpRequestException(
            "Não foi possível conectar a nenhum endereço IP público validado.", ultimoErro);
    }
});
 
builder.Services.AddScoped<AnaliseService>();
 
var allowedOrigins = builder.Configuration
    .GetSection("Cors:AllowedOrigins").Get<string[]>() ?? Array.Empty<string>();
 
builder.Services.AddCors(options =>
{
    options.AddPolicy("DefaultPolicy", policy =>
    {
        if (allowedOrigins.Length > 0)
            policy.WithOrigins(allowedOrigins).AllowAnyHeader().AllowAnyMethod();
    });
});
 
builder.Services.AddRateLimiter(options =>
{
    options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
    options.GlobalLimiter = PartitionedRateLimiter.Create<HttpContext, string>(context =>
    {
        var key = $"ip:{context.Connection.RemoteIpAddress?.ToString() ?? "unknown"}";
        return RateLimitPartition.GetFixedWindowLimiter(key, _ =>
            new FixedWindowRateLimiterOptions
            {
                PermitLimit = 10,
                Window = TimeSpan.FromMinutes(1),
                QueueLimit = 0,
                AutoReplenishment = true
            });
    });
});
 
// Só confia em proxies explicitamente cadastrados. Não habilite confiança irrestrita.
var trustedProxyStrings = builder.Configuration
    .GetSection("ReverseProxy:KnownProxies").Get<string[]>() ?? Array.Empty<string>();
 
builder.Services.Configure<ForwardedHeadersOptions>(options =>
{
    options.ForwardedHeaders =
        ForwardedHeaders.XForwardedFor | ForwardedHeaders.XForwardedProto;
    options.ForwardLimit = 1;
    options.RequireHeaderSymmetry = true;
    options.KnownNetworks.Clear();
    options.KnownProxies.Clear();
 
    foreach (var proxy in trustedProxyStrings)
    {
        if (!IPAddress.TryParse(proxy, out var proxyIp))
            throw new InvalidOperationException(
                $"ReverseProxy:KnownProxies contém IP inválido: '{proxy}'.");
        options.KnownProxies.Add(proxyIp);
    }
});
 
var app = builder.Build();
 
app.UseForwardedHeaders();
 
app.UseExceptionHandler(errorApp =>
{
    errorApp.Run(async context =>
    {
        context.Response.StatusCode = StatusCodes.Status500InternalServerError;
        context.Response.ContentType = "application/json";
        await context.Response.WriteAsJsonAsync(new { erro = "Erro interno no servidor." });
    });
});
 
if (app.Environment.IsDevelopment())
{
    app.UseSwagger();
    app.UseSwaggerUI();
}
else
{
    app.UseHsts();
}
 
app.UseHttpsRedirection();
app.UseCors("DefaultPolicy");
app.UseRateLimiter();
app.MapControllers();
 
app.MapGet("/health", () => Results.Ok(new
{
    status = "Saudável",
    timestamp = DateTime.UtcNow
}));
 
app.Run();
 
public partial class Program { }
'@ | Set-Content -Path "CyberCheckPro.Api/Program.cs" -Encoding UTF8
 
 
# 14. CyberCheckPro.Tests/SegurancaTests.cs
@'
using System.Net;
using CyberCheckPro.Api.Services;
using CyberCheckPro.Api.Validators;
using Xunit;
 
namespace CyberCheckPro.Tests;
 
public class SegurancaTests
{
    [Theory]
    [InlineData("0.0.0.0")]
    [InlineData("127.0.0.1")]
    [InlineData("10.0.0.5")]
    [InlineData("100.64.0.1")]
    [InlineData("169.254.169.254")]
    [InlineData("172.16.0.1")]
    [InlineData("192.0.2.1")]
    [InlineData("192.168.1.10")]
    [InlineData("198.51.100.1")]
    [InlineData("203.0.113.1")]
    [InlineData("224.0.0.1")]
    [InlineData("::")]
    [InlineData("::1")]
    [InlineData("::ffff:127.0.0.1")]
    [InlineData("fc00::1")]
    [InlineData("fe80::1")]
    [InlineData("ff02::1")]
    [InlineData("2001:db8::1")]
    [InlineData("2001:0000::1")]
    [InlineData("2002::1")]
    public void EhIpBloqueado_DeveBloquearFaixasPrivadasDocumentacaoEReservadas(string ipString)
    {
        Assert.True(UrlSsrfValidator.EhIpBloqueado(IPAddress.Parse(ipString)));
    }
 
    [Theory]
    [InlineData("93.184.216.34")]
    [InlineData("1.1.1.1")]
    [InlineData("2606:4700:4700::1111")]
    public void EhIpBloqueado_DevePermitirIpPublico(string ipString)
    {
        Assert.False(UrlSsrfValidator.EhIpBloqueado(IPAddress.Parse(ipString)));
    }
 
    [Theory]
    [InlineData("ftp://example.com")]
    [InlineData("file:///etc/passwd")]
    [InlineData("http://user:pass@example.com")]
    [InlineData("http://localhost/admin")]
    [InlineData("http://sub.localhost/admin")]
    [InlineData("http://127.0.0.1")]
    [InlineData("http://[::1]/")]
    [InlineData("not-a-url")]
    public void EhUrlPermitida_DeveBloquearUrlsInvalidasOuPerigosas(string url)
    {
        Assert.False(UrlSsrfValidator.EhUrlPermitida(url, out _, out _));
    }
 
    [Theory]
    [InlineData("http://user:pass@example.com")]
    [InlineData("http://localhost/admin")]
    [InlineData("https://example.com")]
    [InlineData("http://example.com")]
    public void CasosDeUrlDaEtapa14_DevemTerSintaxeDeTesteValida(string url)
    {
        var permitido = UrlSsrfValidator.EhUrlPermitida(url, out _, out _);
        if (url.Contains("user:pass", StringComparison.Ordinal) ||
            url.Contains("localhost", StringComparison.Ordinal))
            Assert.False(permitido);
        else
            Assert.True(permitido);
    }
 
    [Theory]
    [InlineData(0, "Baixo")]
    [InlineData(20, "Baixo")]
    [InlineData(35, "Médio")]
    [InlineData(60, "Alto")]
    [InlineData(90, "Crítico")]
    public void ClassificarRisco_DeveRetornarNivelCorreto(int nota, string esperado)
    {
        Assert.Equal(esperado, AnaliseService.ClassificarRisco(nota));
    }
}
'@ | Set-Content -Path "CyberCheckPro.Tests/SegurancaTests.cs" -Encoding UTF8
 
 
# 15. Configuração PostgreSQL segura (não grava senha no repositório).
if (!(Test-Path "CyberCheckPro.Api/appsettings.Development.json")) {
    @'
{
  "ConnectionStrings": {
    "DefaultConnection": ""
  },
  "Cors": {
    "AllowedOrigins": [ "https://localhost:3000" ]
  },
  "ReverseProxy": {
    "KnownProxies": [ "127.0.0.1", "::1" ]
  },
  "Logging": {
    "LogLevel": {
      "Default": "Information",
      "Microsoft.AspNetCore": "Warning"
    }
  }
}
'@ | Set-Content -Path "CyberCheckPro.Api/appsettings.Development.json" -Encoding UTF8
}
 
# Ignora configurações locais que podem conter credenciais.
$gitignorePath = ".gitignore"
$gitignoreText = if (Test-Path $gitignorePath) { Get-Content $gitignorePath -Raw } else { "" }
if ($gitignoreText -notmatch 'appsettings\.Development\.json') {
    Add-Content -Path $gitignorePath -Value "`n# Configurações locais e segredos`n**/appsettings.Development.json`n**/appsettings.*.local.json"
}
 
# 16. Restore, compilação e testes.
Invoke-DotNet -Argumentos @("restore", $solution)
 
if (!$PularCompilacao) {
    # Cada comando é validado individualmente. Qualquer código diferente de zero
    # encerra o script e impede que a etapa de migrations seja alcançada.
    Invoke-DotNet -Argumentos @("build", $solution, "--no-restore")
    Invoke-DotNet -Argumentos @("test", $solution, "--no-build")
}
else {
    Write-Warning "Compilação e testes foram pulados por -PularCompilacao."
    if (!$PularMigrations) {
        throw "As migrations foram bloqueadas porque a compilação/testes foram pulados. Use -PularMigrations ou execute sem -PularCompilacao."
    }
}
 
# 17. Migrations do PostgreSQL usando dotnet-ef GLOBAL.
if ($PularMigrations) {
    Write-Host "Etapa de migrations ignorada por -PularMigrations. Nenhuma migration foi criada ou aplicada." -ForegroundColor Yellow
}
else {
    # A ferramenta é global: não cria manifesto local e não executa 'dotnet tool run'.
    try {
        $efVersionOutput = Invoke-DotNet -Argumentos @("ef", "--version") -CapturarSaida
    }
    catch {
        throw "dotnet-ef global não está disponível. Instale com: dotnet tool install --global dotnet-ef --version $EfToolVersion. Depois, abra um novo PowerShell. Detalhes: $($_.Exception.Message)"
    }
 
    $efVersionText = $efVersionOutput -join " "
    if ($efVersionText -notmatch [regex]::Escape($EfToolVersion)) {
        throw "Versão global do dotnet-ef incompatível. Esperada: $EfToolVersion. Encontrada: '$efVersionText'. Atualize com: dotnet tool update --global dotnet-ef --version $EfToolVersion"
    }
    Write-Host "dotnet-ef global validado: $EfToolVersion" -ForegroundColor Green
 
    # A connection string só é obrigatória para aplicar no banco.
    # A factory de design-time permite gerar a migration sem abrir conexão.
    $migrationPath = "CyberCheckPro.Api/Migrations"
    $existingMigrations = @(
        Get-ChildItem -Path $migrationPath -Filter "*.cs" -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '^\d+_.*\.cs$' }
    )
 
    if ($existingMigrations.Count -eq 0) {
        Write-Host "Criando migration inicial..." -ForegroundColor Cyan
        Invoke-DotNet -Argumentos @(
            "ef", "migrations", "add", "InitialCreate",
            "--project", "CyberCheckPro.Api",
            "--startup-project", "CyberCheckPro.Api",
            "--output-dir", "Migrations"
        )
    }
    else {
        Write-Host "Migrations existentes encontradas. Nenhuma migration inicial duplicada será criada." -ForegroundColor Green
    }
 
    if ($ExecutarMigrations) {
        if ([string]::IsNullOrWhiteSpace($env:ConnectionStrings__DefaultConnection)) {
            throw "Configure ConnectionStrings__DefaultConnection antes de atualizar o PostgreSQL. Consulte as instruções de configuração exibidas após a execução do script."
        }
 
        Invoke-DotNet -Argumentos @(
            "ef", "database", "update",
            "--project", "CyberCheckPro.Api",
            "--startup-project", "CyberCheckPro.Api"
        )
        Write-Host "Banco PostgreSQL atualizado com sucesso!" -ForegroundColor Green
    }
    else {
        Write-Host "Migration verificada/criada. O PostgreSQL não foi atualizado; use -ExecutarMigrations para aplicar." -ForegroundColor Yellow
    }
}
 
Write-Host ""
Write-Host "Script concluído. Revise a configuração PostgreSQL e os proxies confiáveis antes de publicar." -ForegroundColor Green
Write-Host "Para configurar a conexão nesta sessão PowerShell:" -ForegroundColor Cyan
Write-Host '$env:ConnectionStrings__DefaultConnection = "Host=localhost;Port=5432;Database=cybercheckpro;Username=postgres;Password=SUA_SENHA"'
Write-Host "Depois execute com -ExecutarMigrations. Não grave a senha no script nem no repositório." -ForegroundColor Yellow


