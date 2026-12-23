using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace CyberCheckPro.Api.Migrations
{
    /// <inheritdoc />
    public partial class InitialCreate : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateTable(
                name: "analises",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    url = table.Column<string>(type: "character varying(2048)", maxLength: 2048, nullable: false),
                    status_code_http = table.Column<int>(type: "integer", nullable: true),
                    tempo_resposta_ms = table.Column<long>(type: "bigint", nullable: false),
                    nota_risco = table.Column<int>(type: "integer", nullable: false),
                    nivel_risco = table.Column<string>(type: "character varying(32)", maxLength: 32, nullable: false),
                    data_criacao = table.Column<DateTime>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_analises", x => x.id);
                    table.CheckConstraint("ck_analises_nota_risco", "nota_risco >= 0 AND nota_risco <= 100");
                    table.CheckConstraint("ck_analises_tempo_resposta", "tempo_resposta_ms >= 0");
                });

            migrationBuilder.CreateTable(
                name: "resultados_categoria",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    categoria = table.Column<string>(type: "character varying(100)", maxLength: 100, nullable: false),
                    passou = table.Column<bool>(type: "boolean", nullable: false),
                    impacto_nota = table.Column<int>(type: "integer", nullable: false),
                    detalhe = table.Column<string>(type: "character varying(500)", maxLength: 500, nullable: false),
                    analise_id = table.Column<Guid>(type: "uuid", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_resultados_categoria", x => x.id);
                    table.ForeignKey(
                        name: "FK_resultados_categoria_analises_analise_id",
                        column: x => x.analise_id,
                        principalTable: "analises",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateIndex(
                name: "ix_analises_data_criacao",
                table: "analises",
                column: "data_criacao");

            migrationBuilder.CreateIndex(
                name: "ix_resultados_categoria_analise_id",
                table: "resultados_categoria",
                column: "analise_id");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "resultados_categoria");

            migrationBuilder.DropTable(
                name: "analises");
        }
    }
}
