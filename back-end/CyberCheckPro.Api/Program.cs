using System.Net;
using System.Net.Sockets;
using System.Threading.RateLimiting;
using CyberCheckPro.Api.Infrastructure;
using CyberCheckPro.Api.Services;
using CyberCheckPro.Api.Validators;
using Microsoft.AspNetCore.HttpOverrides;
using Microsoft.EntityFrameworkCore;
 
var builder = WebApplication.CreateBuilder(args);
 
builder.Services.AddControllers();
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen();
 
var connectionString = builder.Configuration.GetConnectionString("DefaultConnection");
if (string.IsNullOrWhiteSpace(connectionString))
{
    throw new InvalidOperationException(
        "ConnectionStrings:DefaultConnection nÃ£o configurada. Defina ConnectionStrings__DefaultConnection.");
}
 
connectionString = connectionString.Trim().Trim('"');
if (connectionString.StartsWith("DATABASE_URL=", StringComparison.OrdinalIgnoreCase))
    connectionString = connectionString["DATABASE_URL=".Length..].Trim().Trim('"');

var neonMatch = System.Text.RegularExpressions.Regex.Match(
    connectionString, @"postgres(?:ql)?://[^\s""]+");
if (neonMatch.Success)
    connectionString = neonMatch.Value;

if (Uri.TryCreate(connectionString, UriKind.Absolute, out var neonUri) &&
    (neonUri.Scheme == "postgres" || neonUri.Scheme == "postgresql"))
{
    var partes = neonUri.UserInfo.Split(':', 2);
    connectionString =
        $"Host={neonUri.Host};Port={(neonUri.Port > 0 ? neonUri.Port : 5432)};" +
        $"Database={neonUri.AbsolutePath.TrimStart('/')};" +
        $"Username={Uri.UnescapeDataString(partes[0])};" +
        $"Password={Uri.UnescapeDataString(partes[1])};" +
        "SSL Mode=Require;Trust Server Certificate=true";
}

builder.Services.AddDbContext<AppDbContext>(options =>
    options.UseNpgsql(connectionString, npgsql =>
        npgsql.EnableRetryOnFailure(3, TimeSpan.FromSeconds(5), null)));
 
builder.Services.AddHttpClient("ScannerClient", client =>
{
    client.Timeout = TimeSpan.FromSeconds(15);
    client.DefaultRequestHeaders.UserAgent.ParseAdd("CyberCheckPro/2.0");
})
.ConfigurePrimaryHttpMessageHandler(() => new SocketsHttpHandler
{
    AllowAutoRedirect = false,
    UseProxy = false,
    PooledConnectionLifetime = TimeSpan.FromMinutes(2),
    ConnectTimeout = TimeSpan.FromSeconds(8),
    MaxResponseHeadersLength = 32,
    ConnectCallback = async (context, cancellationToken) =>
    {
        // A resoluÃ§Ã£o e a validaÃ§Ã£o acontecem no momento de cada conexÃ£o.
        // O socket conecta diretamente ao IP validado, sem uma segunda consulta DNS.
        var ips = await UrlSsrfValidator.ResolverEValidarIpsAsync(
            context.DnsEndPoint.Host, cancellationToken);
 
        Exception? ultimoErro = null;
        foreach (var ip in ips)
        {
            var socket = new Socket(ip.AddressFamily, SocketType.Stream, ProtocolType.Tcp)
            {
                NoDelay = true
            };
 
            try
            {
                await socket.ConnectAsync(
                    new IPEndPoint(ip, context.DnsEndPoint.Port), cancellationToken);
                return new NetworkStream(socket, ownsSocket: true);
            }
            catch (Exception ex) when (ex is SocketException or OperationCanceledException)
            {
                socket.Dispose();
                ultimoErro = ex;
                if (ex is OperationCanceledException)
                    throw;
            }
        }
 
        throw new HttpRequestException(
            "NÃ£o foi possÃ­vel conectar a nenhum endereÃ§o IP pÃºblico validado.", ultimoErro);
    }
});
 
builder.Services.AddScoped<AnaliseService>();
 
var allowedOrigins = builder.Configuration
    .GetSection("Cors:AllowedOrigins").Get<string[]>() ?? Array.Empty<string>();

// OrigensObrigatoriasCyberCheck
allowedOrigins = allowedOrigins
    .Concat(new[] { "https://aws-security-analyzer.vercel.app", "http://127.0.0.1:5500", "http://localhost:5500" })
    .Where(origem => !string.IsNullOrWhiteSpace(origem))
    .Select(origem => origem.Trim().TrimEnd('/'))
    .Distinct(StringComparer.OrdinalIgnoreCase)
    .ToArray();
 
builder.Services.AddCors(options =>
{
    options.AddPolicy("DefaultPolicy", policy =>
    {
        if (allowedOrigins.Length > 0)
            policy.WithOrigins(allowedOrigins).AllowAnyHeader().AllowAnyMethod();
    });
});
 
builder.Services.AddRateLimiter(options =>
{
    options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
    options.GlobalLimiter = PartitionedRateLimiter.Create<HttpContext, string>(context =>
    {
        var key = $"ip:{context.Connection.RemoteIpAddress?.ToString() ?? "unknown"}";
        return RateLimitPartition.GetFixedWindowLimiter(key, _ =>
            new FixedWindowRateLimiterOptions
            {
                PermitLimit = 10,
                Window = TimeSpan.FromMinutes(1),
                QueueLimit = 0,
                AutoReplenishment = true
            });
    });
});
 
// SÃ³ confia em proxies explicitamente cadastrados. NÃ£o habilite confianÃ§a irrestrita.
var trustedProxyStrings = builder.Configuration
    .GetSection("ReverseProxy:KnownProxies").Get<string[]>() ?? Array.Empty<string>();
 
builder.Services.Configure<ForwardedHeadersOptions>(options =>
{
    options.ForwardedHeaders =
        ForwardedHeaders.XForwardedFor | ForwardedHeaders.XForwardedProto;
    options.ForwardLimit = 1;
    options.RequireHeaderSymmetry = true;
    options.KnownNetworks.Clear();
    options.KnownProxies.Clear();
 
    foreach (var proxy in trustedProxyStrings)
    {
        if (!IPAddress.TryParse(proxy, out var proxyIp))
            throw new InvalidOperationException(
                $"ReverseProxy:KnownProxies contÃ©m IP invÃ¡lido: '{proxy}'.");
        options.KnownProxies.Add(proxyIp);
    }
});
 
var app = builder.Build();

using (var escopo = app.Services.CreateScope())
{
    var banco = escopo.ServiceProvider.GetRequiredService<AppDbContext>();
    await banco.Database.MigrateAsync();
}
 
app.UseForwardedHeaders();
 
app.UseExceptionHandler(errorApp =>
{
    errorApp.Run(async context =>
    {
        context.Response.StatusCode = StatusCodes.Status500InternalServerError;
        context.Response.ContentType = "application/json";
        await context.Response.WriteAsJsonAsync(new { erro = "Erro interno no servidor." });
    });
});
 
app.UseSwagger();
app.UseSwaggerUI();
if (!app.Environment.IsDevelopment()) app.UseHsts();
 
// Render termina HTTPS no proxy; nao redirecionar internamente.
app.UseCors("DefaultPolicy");
app.UseRateLimiter();
app.MapControllers();
 
app.MapGet("/health", () => Results.Ok(new
{
    status = "SaudÃ¡vel",
    timestamp = DateTime.UtcNow
}));
 
app.Run();
 
public partial class Program { }







