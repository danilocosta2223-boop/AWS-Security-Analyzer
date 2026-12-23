using System.Net.Security;
using System.Net.Sockets;
using System.Security.Cryptography.X509Certificates;

namespace CyberCheckPro.Api.Services;

public static class CertificadoSslService
{
    public static async Task<(bool Ok, string Detalhe, int Impacto)> VerificarAsync(string host, CancellationToken ct = default)
    {
        try
        {
            using var tcp = new TcpClient();
            await tcp.ConnectAsync(host, 443, ct);

            X509Certificate2? certificado = null;
            SslPolicyErrors erros = SslPolicyErrors.None;

            using var ssl = new SslStream(tcp.GetStream(), false, (sender, cert, chain, policyErrors) =>
            {
                erros = policyErrors;
                if (cert is not null) certificado = new X509Certificate2(cert);
                return true;
            });

            await ssl.AuthenticateAsClientAsync(new SslClientAuthenticationOptions { TargetHost = host }, ct);

            if (certificado is null) return (false, "Certificado SSL não encontrado.", 20);

            var dias = (certificado.NotAfter.ToUniversalTime() - DateTime.UtcNow).Days;
            var emissor = certificado.Issuer;

            if (erros != SslPolicyErrors.None) return (false, $"Certificado com problema de validação ({erros}). Emissor: {emissor}. Vence em {dias} dia(s).", 20);
            if (dias < 0) return (false, $"Certificado vencido há {-dias} dia(s). Emissor: {emissor}.", 25);
            if (dias <= 30) return (false, $"Certificado vence em {dias} dia(s). Emissor: {emissor}.", 10);

            return (true, $"Certificado válido, vence em {dias} dia(s). Emissor: {emissor}.", 0);
        }
        catch (Exception ex)
        {
            return (false, $"Não foi possível verificar o certificado SSL: {ex.Message}", 15);
        }
    }
}
