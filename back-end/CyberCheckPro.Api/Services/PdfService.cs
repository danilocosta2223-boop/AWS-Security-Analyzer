using System.Globalization;
using System.Text;
using CyberCheckPro.Api.Dtos;
using QuestPDF.Fluent;
using QuestPDF.Helpers;
using QuestPDF.Infrastructure;

namespace CyberCheckPro.Api.Services;

/// <summary>
/// Gera o relatório PDF premium do CyberCheck PRO.
/// Usa somente os dados reais da análise: nada é inventado.
/// Nota de segurança = 100 - NotaRisco (quanto maior, melhor).
/// </summary>
public static class PdfService
{
    // Identidade visual do site: azul-marinho + ciano.
    private const string AzulMarinho = "#0B1F3A";
    private const string AzulPainel = "#102A4C";
    private const string Ciano = "#22B8F0";
    private const string CianoClaro = "#E6F6FE";
    private const string Texto = "#16283F";
    private const string TextoSuave = "#52677D";
    private const string Linha = "#D7E6F2";
    private const string Verde = "#159947";
    private const string Amarelo = "#D97706";
    private const string Vermelho = "#DC2626";

    public static byte[] Gerar(AnaliseResponse a)
    {
        QuestPDF.Settings.License = LicenseType.Community;

        var resultados = a.Resultados ?? new List<ResultadoCategoriaDto>();
        var notaSeguranca = Math.Clamp(100 - a.NotaRisco, 0, 100);
        var aprovados = resultados.Count(r => r.Passou);
        var falhas = resultados.Where(r => !r.Passou)
                               .OrderByDescending(r => r.ImpactoNota)
                               .ToList();
        var corNota = notaSeguranca >= 80 ? Verde : notaSeguranca >= 50 ? Amarelo : Vermelho;
        var data = a.DataCriacao.Kind == DateTimeKind.Utc
            ? a.DataCriacao.ToLocalTime()
            : a.DataCriacao;

        // Impacto somado por categoria (para o gráfico de barras).
        var impactoPorCategoria = resultados
            .GroupBy(r => r.Categoria)
            .Select(g => new { Categoria = g.Key, Impacto = g.Sum(r => Math.Max(0, r.ImpactoNota)) })
            .OrderByDescending(x => x.Impacto)
            .ToList();
        var maiorImpacto = Math.Max(1, impactoPorCategoria.Select(x => x.Impacto).DefaultIfEmpty(0).Max());

        return Document.Create(container =>
        {
            container.Page(page =>
            {
                page.Size(PageSizes.A4);
                page.Margin(36);
                page.DefaultTextStyle(x => x.FontSize(10).FontColor(Texto).LineHeight(1.35f));

                // ---------- Cabeçalho ----------
                page.Header().Background(AzulMarinho).Padding(14).Row(row =>
                {
                    row.RelativeItem().Column(col =>
                    {
                        col.Item().Text("CyberCheck PRO").FontSize(18).Bold().FontColor(Colors.White);
                        col.Item().Text("Relatório técnico de auditoria de segurança")
                            .FontSize(10).FontColor("#BFE9FB");
                    });
                    row.ConstantItem(150).AlignRight().Column(col =>
                    {
                        col.Item().AlignRight().Text("AUDITORIA").FontSize(9).Bold().FontColor(Ciano);
                        col.Item().AlignRight().Text(data.ToString("dd/MM/yyyy HH:mm", CultureInfo.GetCultureInfo("pt-BR")))
                            .FontSize(9).FontColor(Colors.White);
                    });
                });

                page.Content().PaddingTop(14).Column(col =>
                {
                    col.Spacing(11);

                    // ---------- Capa / resumo ----------
                    col.Item().Background(AzulPainel).Border(1).BorderColor(Ciano).Padding(14).Row(row =>
                    {
                        row.RelativeItem().Column(info =>
                        {
                            info.Spacing(4);
                            info.Item().Text("Alvo auditado").FontSize(9).Bold().FontColor(Ciano);
                            info.Item().Text(a.Url).FontSize(15).Bold().FontColor(Colors.White);
                            info.Item().Text($"ID da auditoria: {a.Id}").FontSize(8).FontColor("#BFE9FB");
                            info.Item().Text("Este relatório mostra o que foi verificado, a evidência encontrada " +
                                             "e o que corrigir primeiro. Módulo sem dado não é inventado.")
                                .FontSize(9).FontColor("#DCEFFA");
                        });

                        row.ConstantItem(128).Background(corNota).Padding(12).Column(nota =>
                        {
                            nota.Item().AlignCenter().Text("SEGURANÇA").FontSize(9).Bold().FontColor(Colors.White);
                            nota.Item().AlignCenter().Text(t =>
                            {
                                t.Span(notaSeguranca.ToString()).FontSize(38).Bold().FontColor(Colors.White);
                                t.Span("/100").FontSize(13).Bold().FontColor(Colors.White);
                            });
                            nota.Item().AlignCenter().Text($"Risco: {a.NivelRisco}")
                                .FontSize(10).Bold().FontColor(Colors.White);
                        });
                    });

                    // ---------- KPIs ----------
                    col.Item().Row(row =>
                    {
                        row.Spacing(10);
                        Kpi(row, "Status HTTP", a.StatusCodeHttp?.ToString() ?? "Não verificado");
                        Kpi(row, "Tempo de resposta", $"{a.TempoRespostaMs} ms");
                        Kpi(row, "Verificações aprovadas", $"{aprovados} de {resultados.Count}");
                        Kpi(row, "Falhas encontradas", falhas.Count.ToString());
                    });

                    // ---------- Gráfico: impacto por categoria ----------
                    col.Item().Column(grafico =>
                    {
                        grafico.Spacing(6);
                        grafico.Item().Text("Onde a nota perdeu pontos").FontSize(14).Bold().FontColor(AzulMarinho);
                        grafico.Item().Text("Impacto somado por categoria. Barra maior = corrigir primeiro.")
                            .FontSize(9).FontColor(TextoSuave);

                        if (impactoPorCategoria.Count == 0)
                        {
                            grafico.Item().Text("Nenhuma categoria registrada nesta auditoria.").FontColor(TextoSuave);
                        }

                        foreach (var item in impactoPorCategoria)
                        {
                            var fracao = (float)item.Impacto / maiorImpacto;
                            var corBarra = item.Impacto == 0 ? Verde : item.Impacto >= 20 ? Vermelho : Amarelo;

                            grafico.Item().Row(row =>
                            {
                                row.ConstantItem(150).Text(item.Categoria).FontSize(9).Bold();
                                row.RelativeItem().Height(13).Background("#E2E8F0").Row(barra =>
                                {
                                    if (fracao > 0)
                                    {
                                        barra.RelativeItem(Math.Max(0.03f, fracao)).Background(corBarra);
                                        if (fracao < 1)
                                            barra.RelativeItem(1 - Math.Max(0.03f, fracao));
                                    }
                                });
                                row.ConstantItem(58).AlignRight()
                                    .Text(item.Impacto == 0 ? "sem perda" : $"-{item.Impacto} pts")
                                    .FontSize(9).Bold().FontColor(corBarra);
                            });
                        }
                    });

                    // ---------- Tabela de achados ----------
                    col.Item().Column(secao =>
                    {
                        secao.Spacing(6);
                        secao.Item().Text("Achados da auditoria").FontSize(14).Bold().FontColor(AzulMarinho);

                        if (resultados.Count == 0)
                        {
                            secao.Item().Text("Nenhum achado registrado.").FontColor(TextoSuave);
                        }
                        else
                        {
                            secao.Item().Table(table =>
                            {
                                table.ColumnsDefinition(columns =>
                                {
                                    columns.ConstantColumn(72);   // status
                                    columns.ConstantColumn(112);  // categoria
                                    columns.RelativeColumn();     // evidência
                                    columns.ConstantColumn(56);   // impacto
                                });

                                table.Header(header =>
                                {
                                    CabecalhoTabela(header.Cell(), "Status");
                                    CabecalhoTabela(header.Cell(), "Categoria");
                                    CabecalhoTabela(header.Cell(), "Evidência");
                                    CabecalhoTabela(header.Cell(), "Impacto");
                                });

                                var indice = 0;
                                foreach (var r in resultados)
                                {
                                    var fundo = indice++ % 2 == 0 ? "#FFFFFF" : CianoClaro;
                                    Celula(table.Cell(), fundo)
                                        .Text(r.Passou ? "APROVADO" : "FALHA")
                                        .FontSize(8).Bold().FontColor(r.Passou ? Verde : Vermelho);
                                    Celula(table.Cell(), fundo).Text(r.Categoria).FontSize(9).Bold();
                                    Celula(table.Cell(), fundo).Text(r.Detalhe).FontSize(9);
                                    Celula(table.Cell(), fundo).AlignRight()
                                        .Text(r.ImpactoNota == 0 ? "0" : $"-{r.ImpactoNota}")
                                        .FontSize(9).Bold().FontColor(r.ImpactoNota == 0 ? Verde : Vermelho);
                                }
                            });
                        }
                    });

                    // ---------- Plano de ação ----------
                    col.Item().Column(secao =>
                    {
                        secao.Spacing(6);
                        secao.Item().Text("Plano de ação (ordem de prioridade)").FontSize(14).Bold().FontColor(AzulMarinho);

                        if (falhas.Count == 0)
                        {
                            secao.Item().Background("#EAF7EF").Border(1).BorderColor(Verde).Padding(12)
                                .Text("Nenhuma falha encontrada nas verificações realizadas. " +
                                      "Mantenha o monitoramento e repita a auditoria após mudanças no site.")
                                .FontColor(Texto);
                        }

                        var passo = 1;
                        foreach (var falha in falhas)
                        {
                            var numero = passo++;
                            secao.Item().Background(Colors.White).Border(1).BorderColor(Linha).Padding(9).Row(row =>
                            {
                                row.ConstantItem(34).Background(Vermelho).Padding(6).AlignCenter()
                                    .Text(numero.ToString()).FontSize(13).Bold().FontColor(Colors.White);
                                row.RelativeItem().PaddingLeft(10).Column(texto =>
                                {
                                    texto.Spacing(3);
                                    texto.Item().Text(t =>
                                    {
                                        t.Span(falha.Categoria).FontSize(11).Bold().FontColor(AzulMarinho);
                                        t.Span($"  ·  impacto -{falha.ImpactoNota} pts")
                                            .FontSize(9).Bold().FontColor(Vermelho);
                                    });
                                    texto.Item().Text($"Evidência: {falha.Detalhe}").FontSize(9).FontColor(TextoSuave);
                                    texto.Item().Text($"Como corrigir: {Orientacao(falha.Categoria)}").FontSize(9);
                                    texto.Item().Text("Validar: repetir a auditoria e confirmar que este item passou.")
                                        .FontSize(9).FontColor(TextoSuave);
                                });
                            });
                        }
                    });

                    // ---------- Metodologia e limitações ----------
                    col.Item().Background(CianoClaro).Border(1).BorderColor(Ciano).Padding(11).Column(secao =>
                    {
                        secao.Spacing(5);
                        secao.Item().Text("Metodologia e limitações").FontSize(12).Bold().FontColor(AzulMarinho);
                        secao.Item().Text(
                            "A nota de segurança é 100 menos a nota de risco calculada pelo CyberCheck PRO a partir " +
                            "das verificações executadas nesta auditoria (por exemplo HTTPS, certificado, DNS, " +
                            "cabeçalhos, cookies, redirecionamentos e reputação, conforme os achados acima). " +
                            "Cada falha desconta o impacto indicado na tabela.").FontSize(9);
                        secao.Item().Text(
                            "Limitações: esta é uma análise externa e pontual, feita no momento indicado no cabeçalho. " +
                            "Ela não substitui teste de invasão, revisão de código nem auditoria interna. " +
                            "Item ausente da tabela significa não verificado nesta execução, não significa aprovado. " +
                            "Use o relatório somente em sites próprios ou com autorização.").FontSize(9);
                    });
                });

                // ---------- Rodapé ----------
                page.Footer().PaddingTop(8).Row(row =>
                {
                    row.RelativeItem().Text("CyberCheck PRO · Relatório gerado a partir dos dados reais da auditoria")
                        .FontSize(8).FontColor(TextoSuave);
                    row.ConstantItem(110).AlignRight().Text(t =>
                    {
                        t.Span("Página ").FontSize(8).FontColor(TextoSuave);
                        t.CurrentPageNumber().FontSize(8).FontColor(TextoSuave);
                        t.Span(" de ").FontSize(8).FontColor(TextoSuave);
                        t.TotalPages().FontSize(8).FontColor(TextoSuave);
                    });
                });
            });
        }).GeneratePdf();
    }

    private static void Kpi(RowDescriptor row, string titulo, string valor)
    {
        row.RelativeItem().Background(CianoClaro).Border(1).BorderColor(Linha).Padding(10).Column(col =>
        {
            col.Item().AlignCenter().Text(titulo.ToUpperInvariant()).FontSize(8).Bold().FontColor(TextoSuave);
            col.Item().AlignCenter().Text(valor).FontSize(15).Bold().FontColor(AzulMarinho);
        });
    }

    private static IContainer Celula(IContainer celula, string fundo) =>
        celula.Background(fundo).BorderBottom(1).BorderColor(Linha).Padding(7);

    private static void CabecalhoTabela(IContainer celula, string texto) =>
        celula.Background(AzulMarinho).Padding(7).Text(texto).FontSize(9).Bold().FontColor(Colors.White);

    /// <summary>Orientação genérica e segura por categoria (não inventa evidência).</summary>
    private static string Orientacao(string categoria)
    {
        var c = Normalizar(categoria);

        if (c.Contains("cabecalho") || c.Contains("header"))
            return "configurar os cabeçalhos de segurança HTTP ausentes no servidor ou na aplicação " +
                   "(por exemplo HSTS, Content-Security-Policy, X-Content-Type-Options e Referrer-Policy), " +
                   "testando em homologação antes de publicar.";
        if (c.Contains("certificado") || c.Contains("ssl") || c.Contains("tls"))
            return "renovar ou corrigir o certificado TLS, garantir cadeia completa e validade, " +
                   "e ativar renovação automática para não vencer sem aviso.";
        if (c.Contains("https"))
            return "forçar HTTPS em todo o site, redirecionar HTTP para HTTPS e corrigir conteúdo misto.";
        if (c.Contains("dns") || c.Contains("spf") || c.Contains("dmarc") || c.Contains("dkim"))
            return "publicar ou corrigir os registros DNS de autenticação de e-mail (SPF, DKIM e DMARC) " +
                   "com política gradual, monitorando os relatórios antes de endurecer a regra.";
        if (c.Contains("cookie"))
            return "marcar os cookies com Secure, HttpOnly e SameSite adequados, limitando o escopo ao necessário.";
        if (c.Contains("redirecion"))
            return "reduzir a cadeia de redirecionamentos e apontar direto para a URL final em HTTPS.";
        if (c.Contains("reputa"))
            return "verificar a listagem do domínio, remover conteúdo comprometido se houver e solicitar revisão ao fornecedor da lista.";
        if (c.Contains("status"))
            return "investigar o código de resposta HTTP e corrigir erros do servidor ou da rota auditada.";

        return "revisar a evidência acima com o responsável pelo site, corrigir a configuração relacionada " +
               "e repetir a auditoria para confirmar.";
    }

    private static string Normalizar(string texto)
    {
        var decomposto = texto.Normalize(NormalizationForm.FormD);
        var sb = new StringBuilder();
        foreach (var ch in decomposto)
        {
            if (CharUnicodeInfo.GetUnicodeCategory(ch) != UnicodeCategory.NonSpacingMark)
                sb.Append(char.ToLowerInvariant(ch));
        }
        return sb.ToString();
    }
}
