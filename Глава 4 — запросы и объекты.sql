-- Откройте сценарий в SSMS и выберите базу со схемой VideoContentCoursework.
-- Сценарий создает или обновляет три объекта главы 4 и выполняет отчеты.

CREATE OR ALTER VIEW dbo.vw_AcceptedOrderCosts
AS
SELECT acceptance.OrderId, acceptance.AcceptedAt,
       orders.PaymentState, offer.Cost
FROM dbo.VersionAcceptances AS acceptance
JOIN dbo.Orders AS orders ON orders.OrderId = acceptance.OrderId
JOIN dbo.RequestOffers AS offer
    ON offer.RequestId = orders.RequestId AND offer.OfferId = orders.OfferId;
GO

CREATE OR ALTER PROCEDURE dbo.usp_OrderRevisionSummary
    @OrderId int = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SELECT version.OrderId,
           COUNT(*) AS RevisionCount,
           COUNT(*) - COUNT(revision.ResolvedAt) AS OpenRevisionCount,
           CAST(AVG(DATEDIFF_BIG(SECOND, revision.CreatedAt, revision.ResolvedAt)
               / 3600.0) AS decimal(12, 2)) AS AverageResolutionHours
    FROM dbo.RevisionRequests AS revision
    JOIN dbo.VideoVersions AS version ON version.VersionId = revision.VersionId
    WHERE @OrderId IS NULL OR version.OrderId = @OrderId
    GROUP BY version.OrderId
    ORDER BY OpenRevisionCount DESC, version.OrderId;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_RevisionRequests_CheckResolutionVersion
ON dbo.RevisionRequests
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM inserted AS revision
        JOIN dbo.VideoVersions AS original
            ON original.VersionId = revision.VersionId
        JOIN dbo.VideoVersions AS resolution
            ON resolution.VersionId = revision.ResolvedByVersionId
        WHERE resolution.OrderId <> original.OrderId
           OR resolution.VersionNo <= original.VersionNo
    )
        THROW 51041, N'Исправляющая версия должна быть новее и относиться к тому же заказу.', 1;
END;
GO

SET NOCOUNT ON;

-- Запрос 1. Нагрузка исполнителей и просрочка по согласованному сроку.
DECLARE @AsOfUtc datetime2(0) = '2026-12-08T12:00:00';

SELECT employee.EmployeeId, employee.FullName,
       COUNT(orders.OrderId) AS ActiveOrderCount,
       COUNT(CASE WHEN offer.DueAt < @AsOfUtc THEN 1 END) AS OverdueOrderCount
FROM dbo.Employees AS employee
JOIN dbo.Users AS account ON account.UserId = employee.UserId
JOIN dbo.UserRoles AS assignment ON assignment.UserId = account.UserId
JOIN dbo.Roles AS role ON role.RoleId = assignment.RoleId AND role.Code = 'EXECUTOR'
LEFT JOIN dbo.Orders AS orders
    ON orders.ExecutorId = employee.EmployeeId
    AND orders.State IN ('CREATED', 'IN_PROGRESS', 'REVIEW', 'REVISION')
LEFT JOIN dbo.RequestOffers AS offer
    ON offer.RequestId = orders.RequestId AND offer.OfferId = orders.OfferId
WHERE employee.IsActive = 1 AND account.IsBlocked = 0
GROUP BY employee.EmployeeId, employee.FullName
ORDER BY OverdueOrderCount DESC, ActiveOrderCount DESC, employee.EmployeeId;

-- Запрос 2. Согласованная стоимость принятых заказов по состоянию оплаты.
DECLARE @FromUtc datetime2(0) = '2026-12-01T00:00:00',
        @ToUtcExclusive datetime2(0) = '2026-12-09T00:00:00';

SELECT PaymentState, COUNT(*) AS AcceptedOrderCount,
       SUM(Cost) AS AgreedCostTotal
FROM dbo.vw_AcceptedOrderCosts
WHERE AcceptedAt >= @FromUtc AND AcceptedAt < @ToUtcExclusive
GROUP BY PaymentState
ORDER BY PaymentState;

-- Запрос 3. Сводка доработок по всем заказам; передайте номер для одной карточки.
EXEC dbo.usp_OrderRevisionSummary @OrderId = NULL;
