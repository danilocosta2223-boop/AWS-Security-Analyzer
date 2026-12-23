using CyberCheckPro.Api.Domain;
using Microsoft.EntityFrameworkCore;
 
namespace CyberCheckPro.Api.Infrastructure;
 
public class AppDbContext : DbContext
{
    public AppDbContext(DbContextOptions<AppDbContext> options) : base(options) { }
 
    public DbSet<Analise> Analises => Set<Analise>();
    public DbSet<ResultadoCategoria> ResultadosCategoria => Set<ResultadoCategoria>();
 
    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        modelBuilder.Entity<Analise>(entity =>
        {
            entity.ToTable("analises", table =>
            {
                table.HasCheckConstraint("ck_analises_nota_risco", "nota_risco >= 0 AND nota_risco <= 100");
                table.HasCheckConstraint("ck_analises_tempo_resposta", "tempo_resposta_ms >= 0");
            });
            entity.HasKey(a => a.Id);
            entity.Property(a => a.Id).HasColumnName("id");
            entity.Property(a => a.Url).HasColumnName("url").IsRequired().HasMaxLength(2048);
            entity.Property(a => a.StatusCodeHttp).HasColumnName("status_code_http");
            entity.Property(a => a.TempoRespostaMs).HasColumnName("tempo_resposta_ms");
            entity.Property(a => a.NotaRisco).HasColumnName("nota_risco");
            entity.Property(a => a.NivelRisco).HasColumnName("nivel_risco").IsRequired().HasMaxLength(32);
            entity.Property(a => a.DataCriacao).HasColumnName("data_criacao").HasColumnType("timestamp with time zone");
            entity.HasIndex(a => a.DataCriacao).HasDatabaseName("ix_analises_data_criacao");
            entity.HasMany(a => a.Resultados)
                .WithOne()
                .HasForeignKey(r => r.AnaliseId)
                .OnDelete(DeleteBehavior.Cascade);
        });
 
        modelBuilder.Entity<ResultadoCategoria>(entity =>
        {
            entity.ToTable("resultados_categoria");
            entity.HasKey(r => r.Id);
            entity.Property(r => r.Id).HasColumnName("id");
            entity.Property(r => r.AnaliseId).HasColumnName("analise_id");
            entity.Property(r => r.Categoria).HasColumnName("categoria").IsRequired().HasMaxLength(100);
            entity.Property(r => r.Passou).HasColumnName("passou");
            entity.Property(r => r.ImpactoNota).HasColumnName("impacto_nota");
            entity.Property(r => r.Detalhe).HasColumnName("detalhe").IsRequired().HasMaxLength(500);
            entity.HasIndex(r => r.AnaliseId).HasDatabaseName("ix_resultados_categoria_analise_id");
        });
    }
}
