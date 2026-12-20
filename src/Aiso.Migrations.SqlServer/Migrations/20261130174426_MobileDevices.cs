using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Aiso.Migrations.SqlServer.Migrations
{
    /// <inheritdoc />
    public partial class MobileDevices : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateTable(
                name: "AISO_MOBILE_DEVICE",
                columns: table => new
                {
                    ID = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    NAME = table.Column<string>(type: "nvarchar(256)", maxLength: 256, nullable: false),
                    TOKEN_HASH = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: false),
                    TOKEN_HINT = table.Column<string>(type: "nvarchar(16)", maxLength: 16, nullable: false),
                    APP_ROLE = table.Column<string>(type: "nvarchar(32)", maxLength: 32, nullable: false),
                    ISSUED_BY = table.Column<string>(type: "nvarchar(256)", maxLength: 256, nullable: true),
                    LAST_USED_AT_UTC = table.Column<DateTime>(type: "datetime2", nullable: true),
                    REVOKED_AT_UTC = table.Column<DateTime>(type: "datetime2", nullable: true),
                    REVOKED_BY = table.Column<string>(type: "nvarchar(256)", maxLength: 256, nullable: true),
                    CREATED_AT_UTC = table.Column<DateTime>(type: "datetime2", nullable: false),
                    UPDATED_AT_UTC = table.Column<DateTime>(type: "datetime2", nullable: false),
                    CONCURRENCY_STAMP = table.Column<Guid>(type: "uniqueidentifier", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_AISO_MOBILE_DEVICE", x => x.ID);
                });

            migrationBuilder.CreateIndex(
                name: "IX_MOBILE_DEVICE_TOKEN_HASH",
                table: "AISO_MOBILE_DEVICE",
                column: "TOKEN_HASH",
                unique: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "AISO_MOBILE_DEVICE");
        }
    }
}
