$path = "CyberCheckPro.Api/Services/AnaliseService.cs"
$content = Get-Content -Path $path -Raw
$old = @'
                if (saltos > 0)
'@
$new = @'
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

                if (saltos > 0)
'@
if ($content.Contains("CertificadoSslService.VerificarAsync")) {
    Write-Host "Ja ligado. Nada alterado."
} elseif ($content.Contains($old)) {
    $content = $content.Replace($old, $new)
    Set-Content -Path $path -Value $content -Encoding UTF8
    Write-Host "Certificado ligado no AnaliseService."
} else {
    Write-Host "ERRO: trecho nao encontrado. Nao alterei nada."
}
