using System.Net;
using System.Net.Sockets;
 
namespace CyberCheckPro.Api.Validators;
 
public static class UrlSsrfValidator
{
    public static bool EhUrlPermitida(string urlString, out Uri? uri, out string erro)
    {
        uri = null;
        erro = string.Empty;
 
        if (string.IsNullOrWhiteSpace(urlString) ||
            !Uri.TryCreate(urlString.Trim(), UriKind.Absolute, out var parsed) ||
            (parsed.Scheme != Uri.UriSchemeHttp && parsed.Scheme != Uri.UriSchemeHttps))
        {
            erro = "URL invÃ¡lida. Utilize http:// ou https://.";
            return false;
        }
 
        if (!string.IsNullOrEmpty(parsed.UserInfo))
        {
            erro = "URLs com credenciais embutidas nÃ£o sÃ£o permitidas.";
            return false;
        }
 
        if (string.IsNullOrWhiteSpace(parsed.Host) ||
            parsed.Host.Equals("localhost", StringComparison.OrdinalIgnoreCase) ||
            parsed.Host.EndsWith(".localhost", StringComparison.OrdinalIgnoreCase) ||
            parsed.Host.Equals("local", StringComparison.OrdinalIgnoreCase))
        {
            erro = "Acesso a nomes locais bloqueado (proteÃ§Ã£o SSRF).";
            return false;
        }
 
        if (IPAddress.TryParse(parsed.Host, out var literalIp) && EhIpBloqueado(literalIp))
        {
            erro = "Acesso a endereÃ§o IP interno ou reservado bloqueado (proteÃ§Ã£o SSRF).";
            return false;
        }
 
        uri = parsed;
        return true;
    }
 
    // Bloqueia endereÃ§os nÃ£o roteÃ¡veis globalmente, faixas especiais e mecanismos
    // de transiÃ§Ã£o IPv6 que poderiam encapsular endereÃ§os IPv4 internos.
    public static bool EhIpBloqueado(IPAddress ip)
    {
        if (ip.IsIPv4MappedToIPv6)
            ip = ip.MapToIPv4();
 
        if (IPAddress.IsLoopback(ip) ||
            ip.Equals(IPAddress.Any) ||
            ip.Equals(IPAddress.IPv6Any) ||
            ip.Equals(IPAddress.IPv6None))
            return true;
 
        if (ip.AddressFamily == AddressFamily.InterNetwork)
        {
            var b = ip.GetAddressBytes();
            return b[0] == 0 ||                                      // 0.0.0.0/8
                   b[0] == 10 ||                                     // 10.0.0.0/8
                   (b[0] == 100 && b[1] >= 64 && b[1] <= 127) ||      // 100.64.0.0/10
                   b[0] == 127 ||                                    // 127.0.0.0/8
                   (b[0] == 169 && b[1] == 254) ||                   // link-local / metadata
                   (b[0] == 172 && b[1] >= 16 && b[1] <= 31) ||      // 172.16.0.0/12
                   (b[0] == 192 && b[1] == 0 && b[2] == 0) ||        // IETF protocol assignments
                   (b[0] == 192 && b[1] == 0 && b[2] == 2) ||        // TEST-NET-1
                   (b[0] == 192 && b[1] == 88 && b[2] == 99) ||      // 6to4 relay anycast (deprecated)
                   (b[0] == 192 && b[1] == 168) ||                   // private
                   (b[0] == 198 && (b[1] == 18 || b[1] == 19)) ||    // benchmarking
                   (b[0] == 198 && b[1] == 51 && b[2] == 100) ||     // TEST-NET-2
                   (b[0] == 203 && b[1] == 0 && b[2] == 113) ||      // TEST-NET-3
                   b[0] >= 224;                                      // multicast / reserved
        }
 
        if (ip.AddressFamily == AddressFamily.InterNetworkV6)
        {
            var b = ip.GetAddressBytes();
 
            bool in2000Slash3 = (b[0] & 0xE0) == 0x20;                // global-unicast envelope
            bool uniqueLocal = (b[0] & 0xFE) == 0xFC;                // fc00::/7
            bool documentation = b[0] == 0x20 && b[1] == 0x01 &&
                                 b[2] == 0x0D && b[3] == 0xB8;       // 2001:db8::/32
            bool ietfSpecial = b[0] == 0x20 && b[1] == 0x01 &&
                               (b[2] & 0xFE) == 0x00;                 // 2001::/23 (faixa de uso especial)
            bool teredo = b[0] == 0x20 && b[1] == 0x01 &&
                          b[2] == 0x00 && b[3] == 0x00;              // 2001:0000::/32
            bool benchmarking = b[0] == 0x20 && b[1] == 0x01 &&
                                b[2] == 0x00 && b[3] == 0x02;        // 2001:2::/48
            bool sixToFour = b[0] == 0x20 && b[1] == 0x02;            // 2002::/16
 
            return !in2000Slash3 ||
                   uniqueLocal ||
                   documentation ||
                   ietfSpecial ||
                   teredo ||
                   benchmarking ||
                   sixToFour ||
                   ip.IsIPv6LinkLocal ||
                   ip.IsIPv6SiteLocal ||
                   ip.IsIPv6Multicast;
        }
 
        // FamÃ­lia desconhecida: falha fechada.
        return true;
    }
 
    public static async Task<IPAddress[]> ResolverEValidarIpsAsync(string host, CancellationToken ct)
    {
        IPAddress[] ips;
 
        if (IPAddress.TryParse(host, out var literal))
        {
            ips = new[] { literal };
        }
        else
        {
            ips = await Dns.GetHostAddressesAsync(host, ct);
        }
 
        if (ips.Length == 0)
            throw new InvalidOperationException("NÃ£o foi possÃ­vel resolver o domÃ­nio informado.");
 
        // Se qualquer resposta DNS for privada/reservada, rejeita o host inteiro.
        // Isso impede escolher uma resposta pÃºblica quando outra aponta para rede interna.
        if (ips.Any(EhIpBloqueado))
            throw new InvalidOperationException("O domÃ­nio resolveu para endereÃ§o interno ou reservado (proteÃ§Ã£o SSRF).");
 
        return ips;
    }
 
    // Mantido como auxiliar compatÃ­vel com chamadas antigas.
    public static async Task<IPAddress> ResolverEValidarIpAsync(string host, CancellationToken ct)
    {
        var ips = await ResolverEValidarIpsAsync(host, ct);
        return ips[0];
    }
}
