$ErrorActionPreference="Stop"
@'
using System.Text.Json;
namespace CyberCheckPro.Api.Services;
public static class ReputacaoService
{
 public static async Task<(bool Passou,int Impacto,string Detalhe)> VerificarAsync(string host,CancellationToken ct=default)
 {
  var chave=Environment.GetEnvironmentVariable("VIRUSTOTAL_API_KEY");
  if(string.IsNullOrWhiteSpace(chave)) return (true,0,"Reputacao VirusTotal nao configurada; defina VIRUSTOTAL_API_KEY para ativar.");
  try{
   using var http=new HttpClient{Timeout=TimeSpan.FromSeconds(8)};
   http.DefaultRequestHeaders.Add("x-apikey",chave);
   using var resp=await http.GetAsync($"https://www.virustotal.com/api/v3/domains/{host}",ct);
   if(!resp.IsSuccessStatusCode) return (false,5,$"VirusTotal respondeu {(int)resp.StatusCode}.");
   using var doc=JsonDocument.Parse(await resp.Content.ReadAsStringAsync(ct));
   var stats=doc.RootElement.GetProperty("data").GetProperty("attributes").GetProperty("last_analysis_stats");
   int mal=stats.GetProperty("malicious").GetInt32(); int susp=stats.GetProperty("suspicious").GetInt32();
   int impacto=mal>0?30:(susp>0?15:0);
   return (impacto==0,impacto,$"VirusTotal: {mal} malicioso(s), {susp} suspeito(s).");
  }catch{return (false,5,"Nao foi possivel consultar VirusTotal.");}
 }
}
'@ | Set-Content ".\CyberCheckPro.Api\Services\ReputacaoService.cs" -Encoding UTF8
$arquivo=".\CyberCheckPro.Api\Services\AnaliseService.cs";$texto=Get-Content $arquivo -Raw
if($texto -notmatch "ReputacaoService\.VerificarAsync"){
 $ancora="                var cookies ="
 $bloco=@'
                var reputacao = await ReputacaoService.VerificarAsync(uriAtual.Host, ct);
                pontuacaoRisco += reputacao.Impacto;
                analise.Resultados.Add(new ResultadoCategoria { Categoria="Reputacao do dominio", Passou=reputacao.Passou, ImpactoNota=reputacao.Impacto, Detalhe=reputacao.Detalhe });

'@
 $texto=$texto.Replace($ancora,$bloco+$ancora);Set-Content $arquivo $texto -Encoding UTF8
}
Write-Host "Reputacao instalada" -ForegroundColor Green
