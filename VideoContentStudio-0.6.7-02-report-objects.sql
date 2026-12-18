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
