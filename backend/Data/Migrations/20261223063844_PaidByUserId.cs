using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace GiatUi.Api.Data.Migrations
{
    /// <inheritdoc />
    public partial class PaidByUserId : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<int>(
                name: "PaidByUserId",
                table: "Orders",
                type: "int",
                nullable: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropColumn(
                name: "PaidByUserId",
                table: "Orders");
        }
    }
}
