-- Nhân bản các đơn hiện có (kèm món và lịch sử) thành dữ liệu tải, CHỈ chạy trên GiatUiDb_Audit.
-- Đơn sinh ra có IdempotencyKey 'bench:...' để xóa lại được. Ngày tạo / thanh toán rải trong 60 ngày gần đây.
SET NOCOUNT ON;
IF DB_NAME() <> 'GiatUiDb_Audit' THROW 50000, 'Chi chay tren GiatUiDb_Audit', 1;
DECLARE @target int = $(TARGET), @k int = ISNULL((SELECT MAX(CAST(PARSENAME(REPLACE(IdempotencyKey,':','.'),1) AS int)) FROM Orders WHERE IdempotencyKey LIKE 'bench:%'),0);
WHILE (SELECT COUNT(*) FROM Orders) < @target
BEGIN
  SET @k += 1;
  DECLARE @shift int = (@k * 7) % 60;
  INSERT INTO Orders (CustomerId,ContactName,Phone,Address,PickupAt,DeliveryAt,Note,Status,PaymentMethod,PaymentStatus,PaidAt,Subtotal,ShippingFee,Total,CreatedAt,ScalePhotoUrl,WeighedAt,AppliedFreeShipFrom,AppliedShippingFee,CompensationAmount,ComplaintAt,ComplaintNote,ComplaintResolution,ComplaintResolvedAt,ComplaintStatus,ComplaintType,DeliveryFailCount,LoyaltyDiscount,LoyaltyNote,Rating,ReturnAt,ReviewNote,ReviewedAt,IsWalkIn,PickupFailCount,RefundAmount,RefundNote,RefundedAt,AssignedStaffId,AssignedStaffName,DeliveryPhotoUrl,ItemCount,IdempotencyKey,PaidByName)
  SELECT CustomerId,ContactName,Phone,Address,DATEADD(day,-@shift,PickupAt),DATEADD(day,-@shift,DeliveryAt),Note,Status,PaymentMethod,PaymentStatus,DATEADD(day,-@shift,PaidAt),Subtotal,ShippingFee,Total,DATEADD(day,-@shift,CreatedAt),'',DATEADD(day,-@shift,WeighedAt),AppliedFreeShipFrom,AppliedShippingFee,CompensationAmount,ComplaintAt,ComplaintNote,ComplaintResolution,ComplaintResolvedAt,ComplaintStatus,ComplaintType,DeliveryFailCount,LoyaltyDiscount,LoyaltyNote,Rating,ReturnAt,ReviewNote,ReviewedAt,IsWalkIn,PickupFailCount,RefundAmount,RefundNote,RefundedAt,AssignedStaffId,AssignedStaffName,'',ItemCount,
         CONCAT('bench:',Id,':',@k),PaidByName
  FROM Orders WHERE IdempotencyKey IS NULL OR IdempotencyKey NOT LIKE 'bench:%';
  INSERT INTO OrderItems (OrderId,ServiceId,ServiceName,Unit,UnitPrice,Quantity,EstimatedQuantity)
  SELECT n.Id,i.ServiceId,i.ServiceName,i.Unit,i.UnitPrice,i.Quantity,i.EstimatedQuantity
  FROM Orders n JOIN OrderItems i ON i.OrderId = CAST(PARSENAME(REPLACE(n.IdempotencyKey,':','.'),2) AS int)
  WHERE n.IdempotencyKey LIKE CONCAT('bench:%:',@k);
  INSERT INTO OrderHistories (OrderId,Status,Note,ChangedBy,At,ChangedByUserId)
  SELECT n.Id,h.Status,h.Note,h.ChangedBy,DATEADD(day,-@shift,h.At),h.ChangedByUserId
  FROM Orders n JOIN OrderHistories h ON h.OrderId = CAST(PARSENAME(REPLACE(n.IdempotencyKey,':','.'),2) AS int)
  WHERE n.IdempotencyKey LIKE CONCAT('bench:%:',@k);
END
SELECT COUNT(*) AS orders FROM Orders; SELECT COUNT(*) AS items FROM OrderItems; SELECT COUNT(*) AS histories FROM OrderHistories;
-- Chạy: sqlcmd -S .\SQLEXPRESS -d GiatUiDb_Audit -E -I -v TARGET=10000 -i tests/perf/seed-orders.sql
-- Xóa dữ liệu sinh: DELETE FROM OrderItems WHERE OrderId IN (SELECT Id FROM Orders WHERE IdempotencyKey LIKE 'bench:%'); (tương tự OrderHistories, Notifications) rồi DELETE Orders.
