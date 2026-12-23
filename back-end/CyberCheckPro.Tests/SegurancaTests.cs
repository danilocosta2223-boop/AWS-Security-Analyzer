using System.Net;
using CyberCheckPro.Api.Services;
using CyberCheckPro.Api.Validators;
using Xunit;
 
namespace CyberCheckPro.Tests;
 
public class SegurancaTests
{
    [Theory]
    [InlineData("0.0.0.0")]
    [InlineData("127.0.0.1")]
    [InlineData("10.0.0.5")]
    [InlineData("100.64.0.1")]
    [InlineData("169.254.169.254")]
    [InlineData("172.16.0.1")]
    [InlineData("192.0.2.1")]
    [InlineData("192.168.1.10")]
    [InlineData("198.51.100.1")]
    [InlineData("203.0.113.1")]
    [InlineData("224.0.0.1")]
    [InlineData("::")]
    [InlineData("::1")]
    [InlineData("::ffff:127.0.0.1")]
    [InlineData("fc00::1")]
    [InlineData("fe80::1")]
    [InlineData("ff02::1")]
    [InlineData("2001:db8::1")]
    [InlineData("2001:0000::1")]
    [InlineData("2002::1")]
    public void EhIpBloqueado_DeveBloquearFaixasPrivadasDocumentacaoEReservadas(string ipString)
    {
        Assert.True(UrlSsrfValidator.EhIpBloqueado(IPAddress.Parse(ipString)));
    }
 
    [Theory]
    [InlineData("93.184.216.34")]
    [InlineData("1.1.1.1")]
    [InlineData("2606:4700:4700::1111")]
    public void EhIpBloqueado_DevePermitirIpPublico(string ipString)
    {
        Assert.False(UrlSsrfValidator.EhIpBloqueado(IPAddress.Parse(ipString)));
    }
 
    [Theory]
    [InlineData("ftp://example.com")]
    [InlineData("file:///etc/passwd")]
    [InlineData("http://user:pass@example.com")]
    [InlineData("http://localhost/admin")]
    [InlineData("http://sub.localhost/admin")]
    [InlineData("http://127.0.0.1")]
    [InlineData("http://[::1]/")]
    [InlineData("not-a-url")]
    public void EhUrlPermitida_DeveBloquearUrlsInvalidasOuPerigosas(string url)
    {
        Assert.False(UrlSsrfValidator.EhUrlPermitida(url, out _, out _));
    }
 
    [Theory]
    [InlineData("http://user:pass@example.com")]
    [InlineData("http://localhost/admin")]
    [InlineData("https://example.com")]
    [InlineData("http://example.com")]
    public void CasosDeUrlDaEtapa14_DevemTerSintaxeDeTesteValida(string url)
    {
        var permitido = UrlSsrfValidator.EhUrlPermitida(url, out _, out _);
        if (url.Contains("user:pass", StringComparison.Ordinal) ||
            url.Contains("localhost", StringComparison.Ordinal))
            Assert.False(permitido);
        else
            Assert.True(permitido);
    }
 
    [Theory]
    [InlineData(0, "Baixo")]
    [InlineData(20, "Baixo")]
    [InlineData(35, "MÃ©dio")]
    [InlineData(60, "Alto")]
    [InlineData(90, "CrÃ­tico")]
    public void ClassificarRisco_DeveRetornarNivelCorreto(int nota, string esperado)
    {
        Assert.Equal(esperado, AnaliseService.ClassificarRisco(nota));
    }
}
