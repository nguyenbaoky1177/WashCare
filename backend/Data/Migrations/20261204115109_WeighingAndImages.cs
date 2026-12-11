using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace GiatUi.Api.Data.Migrations
{
    /// <inheritdoc />
    public partial class WeighingAndImages : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<string>(
                name: "ImageUrl",
                table: "Services",
                type: "nvarchar(200)",
                maxLength: 200,
                nullable: false,
                defaultValue: "");

            migrationBuilder.AddColumn<string>(
                name: "ScalePhotoUrl",
                table: "Orders",
                type: "nvarchar(200)",
                maxLength: 200,
                nullable: false,
                defaultValue: "");

            migrationBuilder.AddColumn<DateTime>(
                name: "WeighedAt",
                table: "Orders",
                type: "datetime2",
                nullable: true);

            migrationBuilder.AddColumn<decimal>(
                name: "EstimatedQuantity",
                table: "OrderItems",
                type: "decimal(18,2)",
                precision: 18,
                scale: 2,
                nullable: false,
                defaultValue: 0m);

            // Dữ liệu có sẵn: khai báo ban đầu bằng số lượng hiện tại, đơn đã giặt coi như đã cân, gắn ảnh cho dịch vụ mẫu.
            migrationBuilder.Sql("UPDATE OrderItems SET EstimatedQuantity = Quantity");
            migrationBuilder.Sql("UPDATE Orders SET WeighedAt = CreatedAt WHERE Status IN ('Washing', 'Done', 'Delivering', 'Completed')");
            migrationBuilder.Sql("UPDATE Services SET ImageUrl = '/images/services/wash.svg' WHERE Name = N'Giặt sấy tiêu chuẩn'");
            migrationBuilder.Sql("UPDATE Services SET ImageUrl = '/images/services/express.svg' WHERE Name = N'Giặt sấy hỏa tốc'");
            migrationBuilder.Sql("UPDATE Services SET ImageUrl = '/images/services/suit.svg' WHERE Name = N'Giặt hấp vest / suit'");
            migrationBuilder.Sql("UPDATE Services SET ImageUrl = '/images/services/dress.svg' WHERE Name = N'Giặt hấp áo dài / đầm'");
            migrationBuilder.Sql("UPDATE Services SET ImageUrl = '/images/services/knit.svg' WHERE Name = N'Giặt đồ len / lụa'");
            migrationBuilder.Sql("UPDATE Services SET ImageUrl = '/images/services/sneaker.svg' WHERE Name = N'Giặt giày sneaker'");
            migrationBuilder.Sql("UPDATE Services SET ImageUrl = '/images/services/leather.svg' WHERE Name = N'Chăm sóc giày da'");
            migrationBuilder.Sql("UPDATE Services SET ImageUrl = '/images/services/blanket.svg' WHERE Name = N'Giặt chăn mền'");
            migrationBuilder.Sql("UPDATE Services SET ImageUrl = '/images/services/teddy.svg' WHERE Name = N'Giặt gấu bông'");
            migrationBuilder.Sql("UPDATE Services SET ImageUrl = '/images/services/iron.svg' WHERE Name = N'Ủi đồ'");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropColumn(
                name: "ImageUrl",
                table: "Services");

            migrationBuilder.DropColumn(
                name: "ScalePhotoUrl",
                table: "Orders");

            migrationBuilder.DropColumn(
                name: "WeighedAt",
                table: "Orders");

            migrationBuilder.DropColumn(
                name: "EstimatedQuantity",
                table: "OrderItems");
        }
    }
}
