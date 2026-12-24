using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace GiatUi.Api.Data.Migrations
{
    /// <inheritdoc />
    public partial class AddGeneralSupportChat : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AlterColumn<int>(
                name: "OrderId",
                table: "OrderMessages",
                type: "int",
                nullable: true,
                oldClrType: typeof(int),
                oldType: "int");

            migrationBuilder.AddColumn<int>(
                name: "CustomerId",
                table: "OrderMessages",
                type: "int",
                nullable: false,
                defaultValue: 0);

            migrationBuilder.Sql(
                "UPDATE m SET m.CustomerId = o.CustomerId FROM OrderMessages m INNER JOIN Orders o ON m.OrderId = o.Id WHERE m.CustomerId = 0;");

            migrationBuilder.CreateIndex(
                name: "IX_OrderMessages_CustomerId_OrderId_Id",
                table: "OrderMessages",
                columns: new[] { "CustomerId", "OrderId", "Id" });
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropIndex(
                name: "IX_OrderMessages_CustomerId_OrderId_Id",
                table: "OrderMessages");

            migrationBuilder.DropColumn(
                name: "CustomerId",
                table: "OrderMessages");

            migrationBuilder.AlterColumn<int>(
                name: "OrderId",
                table: "OrderMessages",
                type: "int",
                nullable: false,
                defaultValue: 0,
                oldClrType: typeof(int),
                oldType: "int",
                oldNullable: true);
        }
    }
}
