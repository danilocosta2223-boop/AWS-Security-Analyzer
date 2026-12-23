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
                        Detalhe = "O site final nÃ£o utiliza HTTPS."
                    });
                }
                else
                {
                    analise.Resultados.Add(new ResultadoCategoria
                    {
                        Categoria = "HTTPS",
                        Passou = true,
                        ImpactoNota = 0,
                        Detalhe = "ConexÃ£o encriptada com HTTPS ativa."
                    });
                }
 
                if (uriAtual.Scheme == Uri.UriSchemeHttps)
                {
                    var cert = await CertificadoSslService.VerificarAsync(uriAtual.Host, ct);
                    pontuacaoRisco += cert.Impacto;
                    analise.Resultados.Add(new ResultadoCategoria
                    {
                        Categoria = "Certificado SSL",
                        Passou = cert.Ok,
                        ImpactoNota = cert.Impacto,
                        Detalhe = cert.Detalhe
                    });
                }

                foreach (var dns in await DnsService.VerificarAsync(uriAtual.Host, ct))
                {
                    pontuacaoRisco += dns.Impacto;
                    analise.Resultados.Add(new ResultadoCategoria
                    {
                        Categoria = dns.Categoria,
                        Passou = dns.Passou,
                        ImpactoNota = dns.Impacto,
                        Detalhe = dns.Detalhe
                    });
                }
                if (saltos > 0)
                {
                    analise.Resultados.Add(new ResultadoCategoria
                    {
                        Categoria = "Redirecionamentos",
                        Passou = true,
                        ImpactoNota = 0,
                        Detalhe = $"Redirecionado com seguranÃ§a ({saltos} salto(s))."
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
                        Categoria = "CabeÃ§alhos",
                        Passou = presente,
                        ImpactoNota = presente ? 0 : cabecalho.Value,
                        Detalhe = presente
                            ? $"{cabecalho.Key} configurado."
                            : $"AusÃªncia do cabeÃ§alho {cabecalho.Key}."
                    });
                }
            }
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            stopwatch.Stop();
            _logger.LogInformation("AnÃ¡lise cancelada pelo cliente para {Host}", uriAtual.Host);
            return (false, "AnÃ¡lise cancelada pelo cliente.", null);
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
            _logger.LogWarning(ex, "Bloqueio de seguranÃ§a SSRF ao analisar {Host}", uriAtual.Host);
            return (false, "Destino bloqueado pela polÃ­tica de seguranÃ§a (SSRF).", null);
        }
        catch (SocketException ex)
        {
            stopwatch.Stop();
            _logger.LogWarning(ex, "Falha de DNS ou conexÃ£o para {Host}", uriAtual.Host);
            return (false, "NÃ£o foi possÃ­vel resolver ou conectar ao domÃ­nio informado.", null);
        }
        catch (HttpRequestException ex)
        {
            stopwatch.Stop();
            _logger.LogError(ex, "Erro HTTP ao analisar {Host}", uriAtual.Host);
            return (false, "Falha na comunicaÃ§Ã£o HTTP com o destino.", null);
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
        <= 50 => "MÃ©dio",
        <= 75 => "Alto",
        _ => "CrÃ­tico"
    };
}



