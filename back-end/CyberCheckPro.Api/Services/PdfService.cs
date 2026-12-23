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
