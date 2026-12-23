namespace CyberCheckPro.Api.Domain;
 
public class Analise
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public string Url { get; set; } = string.Empty;
    public int? StatusCodeHttp { get; set; }
    public long TempoRespostaMs { get; set; }
    public int NotaRisco { get; set; } // 0 a 100
    public string NivelRisco { get; set; } = string.Empty; // Baixo, MÃ©dio, Alto, CrÃ­tico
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
