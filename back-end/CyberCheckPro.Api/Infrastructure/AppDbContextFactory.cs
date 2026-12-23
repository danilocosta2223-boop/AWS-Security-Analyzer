using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Design;
 
namespace CyberCheckPro.Api.Infrastructure;
 
public sealed class AppDbContextFactory : IDesignTimeDbContextFactory<AppDbContext>
{
    public AppDbContext CreateDbContext(string[] args)
    {
        // Para gerar migrations, o EF precisa da configuraÃ§Ã£o do provider, mas nÃ£o
        // abre conexÃ£o com o banco. O valor abaixo Ã© apenas um fallback de design-time.
        // Para database update, o script exige a variÃ¡vel ConnectionStrings__DefaultConnection.
        var connectionString = Environment.GetEnvironmentVariable("ConnectionStrings__DefaultConnection")
            ?? "Host=localhost;Port=5432;Database=cybercheckpro;Username=postgres";
 
        var options = new DbContextOptionsBuilder<AppDbContext>()
            .UseNpgsql(connectionString)
            .Options;
 
        return new AppDbContext(options);
    }
}
