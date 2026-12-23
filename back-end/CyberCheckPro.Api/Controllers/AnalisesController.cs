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
            return NotFound(new { erro = "AnÃ¡lise nÃ£o encontrada." });
 
        return Ok(analise);
    }
    [HttpGet("{id:guid}/pdf")]
    public async Task<IActionResult> BaixarPdf(Guid id, CancellationToken ct)
    {
        var analise = await _analiseService.ObterPorIdAsync(id, ct);
        if (analise is null) return NotFound(new { erro = "Analise nao encontrada." });
        return File(PdfService.Gerar(analise), "application/pdf", $"cybercheck-{id}.pdf");
    }
}

