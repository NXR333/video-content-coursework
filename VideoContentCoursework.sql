-- Воссоздание схемы по разделу 4 пояснительной записки.
-- Требуется Microsoft SQL Server 2019 или новее. Запускайте файл целиком.
-- При наличии одноимённой базы сценарий прекращает работу.
:ON ERROR EXIT
USE master;
GO
IF DB_ID(N'VideoContentCoursework') IS NOT NULL
    THROW 50001, N'База VideoContentCoursework уже существует.', 1;
GO
CREATE DATABASE VideoContentCoursework;
GO
ALTER DATABASE VideoContentCoursework SET COMPATIBILITY_LEVEL = 150;
GO
USE VideoContentCoursework;
GO
SET XACT_ABORT ON;
BEGIN TRANSACTION;

CREATE TABLE dbo.Users (
    UserId int IDENTITY(1,1) CONSTRAINT PK_Users PRIMARY KEY,
    Login nvarchar(50) COLLATE Cyrillic_General_100_CI_AS NOT NULL CONSTRAINT UQ_Users_Login UNIQUE,
    PasswordHash varbinary(64) NOT NULL,
    PasswordSalt varbinary(32) NOT NULL,
    PasswordIterations int NOT NULL,
    PasswordAlgorithm varchar(30) NOT NULL,
    IsBlocked bit NOT NULL CONSTRAINT DF_Users_IsBlocked DEFAULT (0),
    CreatedAt datetime2(0) NOT NULL CONSTRAINT DF_Users_CreatedAt DEFAULT (SYSUTCDATETIME()),
    RowVer rowversion NOT NULL,
    CONSTRAINT CK_Users_Login CHECK (LEN(LTRIM(Login)) > 0 AND DATALENGTH(Login) = DATALENGTH(LTRIM(RTRIM(Login)))),
    CONSTRAINT CK_Users_Password CHECK (
        PasswordIterations > 0 AND LEN(LTRIM(PasswordAlgorithm)) > 0
        AND DATALENGTH(PasswordHash) > 0 AND DATALENGTH(PasswordSalt) > 0
    )
);

CREATE TABLE dbo.Roles (
    RoleId int IDENTITY(1,1) CONSTRAINT PK_Roles PRIMARY KEY,
    Code varchar(20) NOT NULL CONSTRAINT UQ_Roles_Code UNIQUE,
    Name nvarchar(50) NOT NULL CONSTRAINT UQ_Roles_Name UNIQUE,
    CONSTRAINT CK_Roles_Labels CHECK (LEN(LTRIM(Code)) > 0 AND LEN(LTRIM(Name)) > 0)
);

CREATE TABLE dbo.UserRoles (
    UserId int NOT NULL,
    RoleId int NOT NULL,
    CONSTRAINT PK_UserRoles PRIMARY KEY (UserId, RoleId),
    CONSTRAINT FK_UserRoles_User FOREIGN KEY (UserId) REFERENCES dbo.Users(UserId),
    CONSTRAINT FK_UserRoles_Role FOREIGN KEY (RoleId) REFERENCES dbo.Roles(RoleId)
);

CREATE TABLE dbo.Customers (
    CustomerId int IDENTITY(1,1) CONSTRAINT PK_Customers PRIMARY KEY,
    UserId int NOT NULL CONSTRAINT UQ_Customers_User UNIQUE,
    FullName nvarchar(150) NOT NULL,
    Phone nvarchar(30) NULL,
    Email nvarchar(254) NULL,
    Organization nvarchar(200) NULL,
    CONSTRAINT FK_Customers_User FOREIGN KEY (UserId) REFERENCES dbo.Users(UserId),
    CONSTRAINT CK_Customers_FullName CHECK (LEN(LTRIM(FullName)) > 0)
);

CREATE TABLE dbo.Employees (
    EmployeeId int IDENTITY(1,1) CONSTRAINT PK_Employees PRIMARY KEY,
    UserId int NOT NULL CONSTRAINT UQ_Employees_User UNIQUE,
    FullName nvarchar(150) NOT NULL,
    Position nvarchar(100) NULL,
    IsActive bit NOT NULL CONSTRAINT DF_Employees_IsActive DEFAULT (1),
    CONSTRAINT FK_Employees_User FOREIGN KEY (UserId) REFERENCES dbo.Users(UserId),
    CONSTRAINT CK_Employees_FullName CHECK (LEN(LTRIM(FullName)) > 0)
);

CREATE TABLE dbo.Services (
    ServiceId int IDENTITY(1,1) CONSTRAINT PK_Services PRIMARY KEY,
    Name nvarchar(100) NOT NULL CONSTRAINT UQ_Services_Name UNIQUE,
    Description nvarchar(1000) NULL,
    IsActive bit NOT NULL CONSTRAINT DF_Services_IsActive DEFAULT (1),
    CONSTRAINT CK_Services_Name CHECK (LEN(LTRIM(Name)) > 0)
);

CREATE TABLE dbo.Requests (
    RequestId int IDENTITY(1,1) CONSTRAINT PK_Requests PRIMARY KEY,
    CustomerId int NOT NULL,
    Title nvarchar(200) NOT NULL,
    Description nvarchar(2000) NOT NULL,
    DesiredDueAt datetime2(0) NOT NULL,
    DesiredBudget decimal(18,2) NOT NULL,
    State varchar(20) NOT NULL CONSTRAINT DF_Requests_State DEFAULT ('NEW'),
    ReviewNote nvarchar(2000) NULL,
    CreatedAt datetime2(0) NOT NULL CONSTRAINT DF_Requests_CreatedAt DEFAULT (SYSUTCDATETIME()),
    RowVer rowversion NOT NULL,
    CONSTRAINT FK_Requests_Customer FOREIGN KEY (CustomerId) REFERENCES dbo.Customers(CustomerId),
    CONSTRAINT CK_Requests_Title CHECK (LEN(LTRIM(Title)) > 0),
    CONSTRAINT CK_Requests_Description CHECK (LEN(LTRIM(Description)) > 0),
    CONSTRAINT CK_Requests_Budget CHECK (DesiredBudget >= 0),
    CONSTRAINT CK_Requests_State CHECK (LEN(LTRIM(State)) > 0)
);

CREATE TABLE dbo.RequestOffers (
    OfferId int IDENTITY(1,1) CONSTRAINT PK_RequestOffers PRIMARY KEY,
    RequestId int NOT NULL,
    OfferNo int NOT NULL,
    Cost decimal(18,2) NOT NULL,
    DueAt datetime2(0) NOT NULL,
    ProposedByEmployeeId int NOT NULL,
    ProposedAt datetime2(0) NOT NULL CONSTRAINT DF_RequestOffers_ProposedAt DEFAULT (SYSUTCDATETIME()),
    ConfirmedAt datetime2(0) NULL,
    ConfirmedByUserId int NULL,
    CONSTRAINT UQ_RequestOffers_Number UNIQUE (RequestId, OfferNo),
    CONSTRAINT UQ_RequestOffers_Owner UNIQUE (RequestId, OfferId),
    CONSTRAINT FK_RequestOffers_Request FOREIGN KEY (RequestId) REFERENCES dbo.Requests(RequestId),
    CONSTRAINT FK_RequestOffers_Employee FOREIGN KEY (ProposedByEmployeeId) REFERENCES dbo.Employees(EmployeeId),
    CONSTRAINT FK_RequestOffers_ConfirmedBy FOREIGN KEY (ConfirmedByUserId) REFERENCES dbo.Users(UserId),
    CONSTRAINT CK_RequestOffers_Number CHECK (OfferNo > 0),
    CONSTRAINT CK_RequestOffers_Cost CHECK (Cost >= 0),
    CONSTRAINT CK_RequestOffers_Confirmation CHECK (
        (ConfirmedAt IS NULL AND ConfirmedByUserId IS NULL)
        OR (ConfirmedAt IS NOT NULL AND ConfirmedByUserId IS NOT NULL AND ConfirmedAt >= ProposedAt)
    )
);

CREATE TABLE dbo.Orders (
    OrderId int IDENTITY(1,1) CONSTRAINT PK_Orders PRIMARY KEY,
    RequestId int NOT NULL CONSTRAINT UQ_Orders_Request UNIQUE,
    OfferId int NOT NULL CONSTRAINT UQ_Orders_Offer UNIQUE,
    ManagerId int NOT NULL,
    ExecutorId int NULL,
    State varchar(20) NOT NULL CONSTRAINT DF_Orders_State DEFAULT ('CREATED'),
    PaymentState varchar(20) NOT NULL CONSTRAINT DF_Orders_PaymentState DEFAULT ('UNPAID'),
    CreatedAt datetime2(0) NOT NULL CONSTRAINT DF_Orders_CreatedAt DEFAULT (SYSUTCDATETIME()),
    ClosedAt datetime2(0) NULL,
    CancelledAt datetime2(0) NULL,
    CancelledByUserId int NULL,
    CancelReason nvarchar(2000) NULL,
    RowVer rowversion NOT NULL,
    CONSTRAINT FK_Orders_Request FOREIGN KEY (RequestId) REFERENCES dbo.Requests(RequestId),
    CONSTRAINT FK_Orders_Offer FOREIGN KEY (RequestId, OfferId) REFERENCES dbo.RequestOffers(RequestId, OfferId),
    CONSTRAINT FK_Orders_Manager FOREIGN KEY (ManagerId) REFERENCES dbo.Employees(EmployeeId),
    CONSTRAINT FK_Orders_Executor FOREIGN KEY (ExecutorId) REFERENCES dbo.Employees(EmployeeId),
    CONSTRAINT FK_Orders_CancelledBy FOREIGN KEY (CancelledByUserId) REFERENCES dbo.Users(UserId),
    CONSTRAINT CK_Orders_State CHECK (State IN ('CREATED','IN_PROGRESS','REVIEW','REVISION','ACCEPTED','CLOSED','CANCELLED')),
    CONSTRAINT CK_Orders_PaymentState CHECK (PaymentState IN ('UNPAID','PARTIAL','PAID')),
    CONSTRAINT CK_Orders_Closure CHECK (
        (State = 'CLOSED' AND ClosedAt IS NOT NULL AND ClosedAt >= CreatedAt)
        OR (State <> 'CLOSED' AND ClosedAt IS NULL)
    ),
    CONSTRAINT CK_Orders_Cancellation CHECK (
        (State = 'CANCELLED' AND CancelledAt IS NOT NULL AND CancelledAt >= CreatedAt
            AND CancelledByUserId IS NOT NULL AND CancelReason IS NOT NULL AND LEN(LTRIM(CancelReason)) > 0)
        OR (State <> 'CANCELLED' AND CancelledAt IS NULL AND CancelledByUserId IS NULL AND CancelReason IS NULL)
    )
);

CREATE TABLE dbo.OrderServices (
    OrderId int NOT NULL,
    ServiceId int NOT NULL,
    CONSTRAINT PK_OrderServices PRIMARY KEY (OrderId, ServiceId),
    CONSTRAINT FK_OrderServices_Order FOREIGN KEY (OrderId) REFERENCES dbo.Orders(OrderId),
    CONSTRAINT FK_OrderServices_Service FOREIGN KEY (ServiceId) REFERENCES dbo.Services(ServiceId)
);

CREATE TABLE dbo.Requirements (
    OrderId int CONSTRAINT PK_Requirements PRIMARY KEY,
    Purpose nvarchar(500) NOT NULL,
    DurationSeconds int NULL,
    Format nvarchar(50) NULL,
    Resolution nvarchar(50) NULL,
    ContentNotes nvarchar(2000) NULL,
    CONSTRAINT FK_Requirements_Order FOREIGN KEY (OrderId) REFERENCES dbo.Orders(OrderId),
    CONSTRAINT CK_Requirements_Purpose CHECK (LEN(LTRIM(Purpose)) > 0),
    CONSTRAINT CK_Requirements_Duration CHECK (DurationSeconds > 0)
);

CREATE TABLE dbo.Tasks (
    TaskId int IDENTITY(1,1) CONSTRAINT PK_Tasks PRIMARY KEY,
    OrderId int NOT NULL,
    AssigneeId int NULL,
    Title nvarchar(200) NOT NULL,
    Description nvarchar(2000) NULL,
    DueAt datetime2(0) NOT NULL,
    State varchar(20) NOT NULL,
    RowVer rowversion NOT NULL,
    CONSTRAINT FK_Tasks_Order FOREIGN KEY (OrderId) REFERENCES dbo.Orders(OrderId),
    CONSTRAINT FK_Tasks_Assignee FOREIGN KEY (AssigneeId) REFERENCES dbo.Employees(EmployeeId),
    CONSTRAINT CK_Tasks_Title CHECK (LEN(LTRIM(Title)) > 0),
    CONSTRAINT CK_Tasks_State CHECK (LEN(LTRIM(State)) > 0)
);

-- Расширение может быть записано с начальной точкой или без неё.
CREATE TABLE dbo.SourceMaterials (
    MaterialId int IDENTITY(1,1) CONSTRAINT PK_SourceMaterials PRIMARY KEY,
    RequestId int NOT NULL,
    StorageKey nvarchar(260) NOT NULL CONSTRAINT UQ_SourceMaterials_StorageKey UNIQUE,
    OriginalName nvarchar(255) NOT NULL,
    Extension varchar(10) NOT NULL,
    FileSize bigint NOT NULL,
    UploadedByUserId int NOT NULL,
    UploadedAt datetime2(0) NOT NULL CONSTRAINT DF_SourceMaterials_UploadedAt DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT FK_SourceMaterials_Request FOREIGN KEY (RequestId) REFERENCES dbo.Requests(RequestId),
    CONSTRAINT FK_SourceMaterials_Uploader FOREIGN KEY (UploadedByUserId) REFERENCES dbo.Users(UserId),
    CONSTRAINT CK_SourceMaterials_Names CHECK (LEN(LTRIM(StorageKey)) > 0 AND LEN(LTRIM(OriginalName)) > 0),
    CONSTRAINT CK_SourceMaterials_Extension CHECK (UPPER(Extension) IN (
        'MP4','MOV','AVI','JPG','JPEG','PNG','PDF','TXT','DOCX',
        '.MP4','.MOV','.AVI','.JPG','.JPEG','.PNG','.PDF','.TXT','.DOCX'
    )),
    CONSTRAINT CK_SourceMaterials_FileSize CHECK (FileSize BETWEEN 1 AND 1073741824)
);

CREATE TABLE dbo.VideoVersions (
    VersionId int IDENTITY(1,1) CONSTRAINT PK_VideoVersions PRIMARY KEY,
    OrderId int NOT NULL,
    VersionNo int NOT NULL,
    StorageKey nvarchar(260) NOT NULL CONSTRAINT UQ_VideoVersions_StorageKey UNIQUE,
    OriginalName nvarchar(255) NOT NULL,
    Extension varchar(10) NOT NULL,
    FileSize bigint NOT NULL,
    PublishedByUserId int NOT NULL,
    PublishedAt datetime2(0) NOT NULL CONSTRAINT DF_VideoVersions_PublishedAt DEFAULT (SYSUTCDATETIME()),
    Explanation nvarchar(2000) NULL,
    OperationId uniqueidentifier NOT NULL CONSTRAINT UQ_VideoVersions_Operation UNIQUE,
    CONSTRAINT UQ_VideoVersions_Number UNIQUE (OrderId, VersionNo),
    CONSTRAINT UQ_VideoVersions_Owner UNIQUE (OrderId, VersionId),
    CONSTRAINT FK_VideoVersions_Order FOREIGN KEY (OrderId) REFERENCES dbo.Orders(OrderId),
    CONSTRAINT FK_VideoVersions_Publisher FOREIGN KEY (PublishedByUserId) REFERENCES dbo.Users(UserId),
    CONSTRAINT CK_VideoVersions_Number CHECK (VersionNo > 0),
    CONSTRAINT CK_VideoVersions_Names CHECK (LEN(LTRIM(StorageKey)) > 0 AND LEN(LTRIM(OriginalName)) > 0),
    CONSTRAINT CK_VideoVersions_Extension CHECK (UPPER(Extension) IN ('MP4','MOV','AVI','.MP4','.MOV','.AVI')),
    CONSTRAINT CK_VideoVersions_FileSize CHECK (FileSize BETWEEN 1 AND 1073741824)
);

CREATE TABLE dbo.RevisionRequests (
    RevisionId int IDENTITY(1,1) CONSTRAINT PK_RevisionRequests PRIMARY KEY,
    VersionId int NOT NULL,
    RequestedByUserId int NOT NULL,
    Remarks nvarchar(2000) NOT NULL,
    CreatedAt datetime2(0) NOT NULL CONSTRAINT DF_RevisionRequests_CreatedAt DEFAULT (SYSUTCDATETIME()),
    ResolvedByVersionId int NULL,
    ResolvedAt datetime2(0) NULL,
    CONSTRAINT FK_RevisionRequests_Version FOREIGN KEY (VersionId) REFERENCES dbo.VideoVersions(VersionId),
    CONSTRAINT FK_RevisionRequests_Requester FOREIGN KEY (RequestedByUserId) REFERENCES dbo.Users(UserId),
    CONSTRAINT FK_RevisionRequests_Resolution FOREIGN KEY (ResolvedByVersionId) REFERENCES dbo.VideoVersions(VersionId),
    CONSTRAINT CK_RevisionRequests_Remarks CHECK (LEN(LTRIM(Remarks)) > 0),
    CONSTRAINT CK_RevisionRequests_Resolution CHECK (
        (ResolvedByVersionId IS NULL AND ResolvedAt IS NULL)
        OR (ResolvedByVersionId IS NOT NULL AND ResolvedByVersionId <> VersionId
            AND ResolvedAt IS NOT NULL AND ResolvedAt >= CreatedAt)
    )
);

CREATE TABLE dbo.VersionAcceptances (
    OrderId int CONSTRAINT PK_VersionAcceptances PRIMARY KEY,
    VersionId int NOT NULL CONSTRAINT UQ_VersionAcceptances_Version UNIQUE,
    AcceptedByUserId int NOT NULL,
    AcceptedAt datetime2(0) NOT NULL CONSTRAINT DF_VersionAcceptances_AcceptedAt DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT FK_VersionAcceptances_Order FOREIGN KEY (OrderId) REFERENCES dbo.Orders(OrderId),
    CONSTRAINT FK_VersionAcceptances_Version FOREIGN KEY (OrderId, VersionId) REFERENCES dbo.VideoVersions(OrderId, VersionId),
    CONSTRAINT FK_VersionAcceptances_Author FOREIGN KEY (AcceptedByUserId) REFERENCES dbo.Users(UserId)
);

CREATE TABLE dbo.Comments (
    CommentId int IDENTITY(1,1) CONSTRAINT PK_Comments PRIMARY KEY,
    OrderId int NULL,
    VersionId int NULL,
    AuthorUserId int NOT NULL,
    [Text] nvarchar(2000) NOT NULL,
    CreatedAt datetime2(0) NOT NULL CONSTRAINT DF_Comments_CreatedAt DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT FK_Comments_Order FOREIGN KEY (OrderId) REFERENCES dbo.Orders(OrderId),
    CONSTRAINT FK_Comments_Version FOREIGN KEY (VersionId) REFERENCES dbo.VideoVersions(VersionId),
    CONSTRAINT FK_Comments_Author FOREIGN KEY (AuthorUserId) REFERENCES dbo.Users(UserId),
    CONSTRAINT CK_Comments_Target CHECK (
        (OrderId IS NOT NULL AND VersionId IS NULL) OR (OrderId IS NULL AND VersionId IS NOT NULL)
    ),
    CONSTRAINT CK_Comments_Text CHECK (LEN(LTRIM([Text])) > 0)
);

CREATE TABLE dbo.OrderHistory (
    HistoryId bigint IDENTITY(1,1) CONSTRAINT PK_OrderHistory PRIMARY KEY,
    OrderId int NOT NULL,
    OldState varchar(20) NULL,
    NewState varchar(20) NOT NULL,
    ActorUserId int NOT NULL,
    ChangedAt datetime2(0) NOT NULL CONSTRAINT DF_OrderHistory_ChangedAt DEFAULT (SYSUTCDATETIME()),
    Reason nvarchar(2000) NULL,
    CONSTRAINT FK_OrderHistory_Order FOREIGN KEY (OrderId) REFERENCES dbo.Orders(OrderId),
    CONSTRAINT FK_OrderHistory_Actor FOREIGN KEY (ActorUserId) REFERENCES dbo.Users(UserId),
    CONSTRAINT CK_OrderHistory_OldState CHECK (OldState IN ('CREATED','IN_PROGRESS','REVIEW','REVISION','ACCEPTED','CLOSED','CANCELLED')),
    CONSTRAINT CK_OrderHistory_NewState CHECK (NewState IN ('CREATED','IN_PROGRESS','REVIEW','REVISION','ACCEPTED','CLOSED','CANCELLED'))
);

CREATE TABLE dbo.AuditLog (
    AuditId bigint IDENTITY(1,1) CONSTRAINT PK_AuditLog PRIMARY KEY,
    ActorUserId int NOT NULL,
    EntityType nvarchar(50) NOT NULL,
    EntityId int NOT NULL,
    [Action] nvarchar(50) NOT NULL,
    OldValue nvarchar(max) NULL,
    NewValue nvarchar(max) NULL,
    ChangedAt datetime2(0) NOT NULL CONSTRAINT DF_AuditLog_ChangedAt DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT FK_AuditLog_Actor FOREIGN KEY (ActorUserId) REFERENCES dbo.Users(UserId),
    CONSTRAINT CK_AuditLog_Labels CHECK (LEN(LTRIM(EntityType)) > 0 AND LEN(LTRIM([Action])) > 0)
);

CREATE INDEX IX_Requests_Customer_Created ON dbo.Requests(CustomerId, CreatedAt);
CREATE INDEX IX_Orders_State_Executor ON dbo.Orders(State, ExecutorId);
CREATE INDEX IX_RequestOffers_Due_Request ON dbo.RequestOffers(DueAt, RequestId);
CREATE INDEX IX_Tasks_Order_Due ON dbo.Tasks(OrderId, DueAt);
CREATE INDEX IX_Comments_Order_Created ON dbo.Comments(OrderId, CreatedAt);
CREATE INDEX IX_Comments_Version_Created ON dbo.Comments(VersionId, CreatedAt);
CREATE INDEX IX_OrderHistory_Order_Changed ON dbo.OrderHistory(OrderId, ChangedAt);
-- Два индекса, состав которых не указан в таблице 4.5.
CREATE INDEX IX_SourceMaterials_Request ON dbo.SourceMaterials(RequestId);
CREATE INDEX IX_RevisionRequests_Version ON dbo.RevisionRequests(VersionId);

INSERT dbo.Roles (Code, Name) VALUES
    ('CUSTOMER', N'Заказчик'),
    ('MANAGER', N'Менеджер'),
    ('EXECUTOR', N'Исполнитель'),
    ('ADMIN', N'Администратор');

COMMIT TRANSACTION;
GO
