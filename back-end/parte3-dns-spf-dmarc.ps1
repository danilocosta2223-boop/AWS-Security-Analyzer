$ErrorActionPreference = "Stop"
$api = ".\CyberCheckPro.Api"
dotnet add "$api\CyberCheckPro.Api.csproj" package DnsClient --version 1.8.0
if ($LASTEXITCODE -ne 0) { throw "Falha ao instalar DnsClient" }

@'
using DnsClient;
using DnsClient.Protocol;

namespace CyberCheckPro.Api.Services;

public static class DnsService
{
    public static async Task<List<(string Categoria, bool Passou, int Impacto, string Detalhe)>> VerificarAsync(string host, CancellationToken ct = default)
    {
        var resultados = new List<(string, bool, int, string)>();
        var dominio = host.StartsWith("www.", StringComparison.OrdinalIgnoreCase) ? host[4..] : host;
        var client = new LookupClient(new LookupClientOptions { Timeout = TimeSpan.FromSeconds(5), Retries = 1 });

        try
        {
            var txt = await client.QueryAsync(dominio, QueryType.TXT, cancellationToken: ct);
            var registros = txt.Answers.TxtRecords().SelectMany(r => r.Text).ToList();
            var spf = registros.FirstOrDefault(r => r.StartsWith("v=spf1", StringComparison.OrdinalIgnoreCase));
            resultados.Add(spf is null
                ? ("DNS SPF", false, 10, "Registro SPF nao encontrado; e-mails do dominio podem ser falsificados com mais facilidade.")
                : ("DNS SPF", true, 0, $"Registro SPF encontrado: {spf}"));
        }
        catch
        {
            resultados.Add(("DNS SPF", false, 10, "Nao foi possivel consultar o registro SPF."));
        }

        try
        {
            var txt = await client.QueryAsync($"_dmarc.{dominio}", QueryType.TXT, cancellationToken: ct);
            var registros = txt.Answers.TxtRecords().SelectMany(r => r.Text).ToList();
            var dmarc = registros.FirstOrDefault(r => r.StartsWith("v=DMARC1", StringComparison.OrdinalIgnoreCase));
            if (dmarc is null)
                resultados.Add(("DNS DMARC", false, 10, "Registro DMARC nao encontrado; sem politica contra falsificacao de e-mail."));
            else if (dmarc.Contains("p=none", StringComparison.OrdinalIgnoreCase))
                resultados.Add(("DNS DMARC", false, 5, $"DMARC apenas monitorando (p=none): {dmarc}"));
            else
                resultados.Add(("DNS DMARC", true, 0, $"Registro DMARC encontrado: {dmarc}"));
        }
        catch
        {
            resultados.Add(("DNS DMARC", false, 10, "Nao foi possivel consultar o registro DMARC."));
        }

        return resultados;
    }
}
'@ | Set-Content "$api\Services\DnsService.cs" -Encoding UTF8

$arquivo = "$api\Services\AnaliseService.cs"
$texto = Get-Content $arquivo -Raw
if ($texto -notmatch "DnsService\.VerificarAsync") {
    $ancora = "                if (saltos > 0)"
    $bloco = @'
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

'@
    if (-not $texto.Contains($ancora)) { throw "Ancora nao encontrada em AnaliseService.cs" }
    $texto = $texto.Replace($ancora, $bloco + $ancora)
    Set-Content $arquivo $texto -Encoding UTF8
}
Write-Host "DNS SPF/DMARC instalado. Rode dotnet build e dotnet test." -ForegroundColor Green
