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
