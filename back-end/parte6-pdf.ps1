$ErrorActionPreference="Stop"
dotnet add .\CyberCheckPro.Api\CyberCheckPro.Api.csproj package QuestPDF --version 2025.7.0
if($LASTEXITCODE -ne 0){throw "QuestPDF falhou"}
@'
using CyberCheckPro.Api.Dtos;
using QuestPDF.Fluent;
using QuestPDF.Helpers;
using QuestPDF.Infrastructure;
namespace CyberCheckPro.Api.Services;
public static class PdfService
{
 public static byte[] Gerar(AnaliseResponse a)
 {
  QuestPDF.Settings.License=LicenseType.Community;
  return Document.Create(c=>c.Page(p=>{
   p.Margin(40);p.Size(PageSizes.A4);
   p.Header().Text("CyberCheck PRO - Relatorio de Seguranca").FontSize(20).Bold();
   p.Content().Column(col=>{
    col.Spacing(8);
    col.Item().Text($"URL: {a.Url}");
    col.Item().Text($"Nota de risco: {a.NotaRisco}/100 ({a.NivelRisco})");
    col.Item().Text($"Status HTTP: {a.StatusCodeHttp} | Tempo: {a.TempoRespostaMs} ms");
    col.Item().Text($"Data: {a.DataCriacao:dd/MM/yyyy HH:mm}");
    foreach(var r in a.Resultados) col.Item().Text($"{(r.Passou?"OK":"FALHA")} - {r.Categoria}: {r.Detalhe} (impacto {r.ImpactoNota})");
   });
   p.Footer().Text("Gerado pelo CyberCheck PRO V2").FontSize(9);
  })).GeneratePdf();
 }
}
'@ | Set-Content .\CyberCheckPro.Api\Services\PdfService.cs -Encoding UTF8
$arquivo=".\CyberCheckPro.Api\Controllers\AnalisesController.cs";$texto=Get-Content $arquivo -Raw
if($texto -notmatch "PdfService\.Gerar"){
 if($texto -notmatch "CyberCheckPro\.Api\.Services"){$texto="using CyberCheckPro.Api.Services;`r`n"+$texto}
 $pos=$texto.LastIndexOf("`n}")
 $bloco=@'

    [HttpGet("{id:guid}/pdf")]
    public async Task<IActionResult> BaixarPdf(Guid id, CancellationToken ct)
    {
        var analise = await _analiseService.ObterPorIdAsync(id, ct);
        if (analise is null) return NotFound(new { erro = "Analise nao encontrada." });
        return File(PdfService.Gerar(analise), "application/pdf", $"cybercheck-{id}.pdf");
    }
'@
 $texto=$texto.Insert($pos,$bloco);Set-Content $arquivo $texto -Encoding UTF8
}
Write-Host "PDF instalado" -ForegroundColor Green
