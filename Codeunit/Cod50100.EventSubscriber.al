codeunit 50100 EventSubscriber
{
    trigger OnRun()
    begin
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Whse.-Sales Release", OnBeforeCreateWhseRequest, '', false, false)]
    local procedure OnBeforeCreateWhseRequest(var WhseRqst: Record "Warehouse Request"; var SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line"; WhseType: Option Inbound,Outbound)
    begin
        WhseRqst."Ship-to Code" := SalesHeader."Ship-to Code";
    end;

    [EventSubscriber(ObjectType::Report, Report::"Get Source Documents", OnBeforeSalesLineOnAfterGetRecord, '', false, false)]
    local procedure OnBeforeSalesLineOnAfterGetRecord(SalesLine: Record "Sales Line"; WarehouseRequest: Record "Warehouse Request"; RequestType: Option; var IsHandled: Boolean; SkipBlockedItem: Boolean)
    var
        SalesHeader: Record "Sales Header";
        Item: Record item;
        ReservationEntry, ReservationEntry2 : Record "Reservation Entry";
        SingleInstance: Codeunit SingleInstance;
        ShippingDate, EmptyDate : date;
        ReservedQty: Decimal;
        PostedPurchRcpt: Record "Purch. Rcpt. Header";
        PostedPurchRcptLine: Record "Purch. Rcpt. Line";
        FillOnInventory: Boolean;
        InventoryAvailable: boolean;
    begin
        SingleInstance.GetWarehouseRequestDate(ShippingDate);
        SingleInstance.GetWarehouseFillonInventory(FillOnInventory);

        if SalesHeader.get(SalesLine."Document Type", SalesLine."Document No.") and (SalesHeader."Shipping Advice" = SalesHeader."Shipping Advice"::Partial) then begin
            if not FillOnInventory then begin
                if ((ShippingDate <> EmptyDate) and (SalesLine."Shipping Date" > ShippingDate)) or (SalesLine."Shipping Date" = EmptyDate) then begin
                    IsHandled := true;
                    exit;
                end;
            end else begin
                if (ShippingDate = EmptyDate) or (SalesLine."Shipping Date" = EmptyDate) or (SalesLine."Requested Delivery Date" > ShippingDate) or (SalesLine."Requested Delivery Date" = EmptyDate) then begin
                    IsHandled := true;
                    exit;
                end;
            end;

            //Item.Reset();
            // Item.SetRange("No.", SalesLine."No.");
            // Item.SetFilter("Location Filter", SalesLine."Location Code");
            // if Item.FindFirst() then;
            Clear(ReservedQty);
            If SalesLine."Shipping Date" <= ShippingDate then Begin
                if not SalesLine."Special Order" then begin
                    SalesLine.CalcFields("Reserved Qty. (Base)");
                    if SalesLine."Reserved Qty. (Base)" <> 0 then begin
                        ReservationEntry.Reset();
                        ReservationEntry.SetRange("Source Type", Database::"Sales Line");
                        ReservationEntry.SetRange("Source Subtype", 1);
                        ReservationEntry.SetRange("Item No.", SalesLine."No.");
                        ReservationEntry.SetRange("Source ID", SalesLine."Document No.");
                        ReservationEntry.SetRange("Source Ref. No.", SalesLine."Line No.");
                        ReservationEntry.SetRange("Reservation Status", ReservationEntry."Reservation Status"::Reservation);
                        if ReservationEntry.FindSet() then
                            repeat
                                if ReservationEntry2.Get(ReservationEntry."Entry No.", not ReservationEntry.Positive) and (ReservationEntry2."Source Type" = Database::"Item Ledger Entry") then
                                    ReservedQty += ReservationEntry2."Quantity (Base)";
                            until ReservationEntry.Next() = 0;
                    end;
                    if SalesLine."Outstanding Qty. (Base)" > (ReservedQty) then
                        IsHandled := true;
                end else begin
                    PostedPurchRcpt.Reset();
                    PostedPurchRcpt.SetRange("Order No.", SalesLine."Special Order Purchase No.");
                    if PostedPurchRcpt.FindSet() then
                        repeat
                            PostedPurchRcptLine.Reset();
                            PostedPurchRcptLine.SetRange("Document No.", PostedPurchRcpt."No.");
                            PostedPurchRcptLine.SetRange("No.", SalesLine."No.");
                            //  if PostedPurchRcptLine.FindFirst() then begin
                            PostedPurchRcptLine.CalcSums(Quantity);
                            ReservedQty += PostedPurchRcptLine.Quantity;

                        Until PostedPurchRcpt.Next() = 0;
                    if SalesLine."Outstanding Qty. (Base)" > (ReservedQty) then
                        IsHandled := true;
                end;
            End else begin
                Item.Reset();
                Item.SetRange("No.", SalesLine."No.");
                if Item.FindFirst() then begin
                    Item.CalcFields(Inventory);
                    Item.CalcFields("Qty. on Sales Order");
                    InventoryAvailable := Item.Inventory >= Item."Qty. on Sales Order";
                end;
                if not inventoryavailable then
                    isHandled := true;
            end;


        end;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Create Pick", OnCreateTempActivityLineOnAfterValidateQuantity, '', false, false)]
    local procedure OnCreateTempActivityLineOnAfterValidateQuantity(var TempWhseActivLine: Record "Warehouse Activity Line" temporary)
    var
        WarehouseShipmentLine: Record "Warehouse Shipment Line";
        CreatePick: Codeunit "Create Pick";
        SingleInstance: Codeunit SingleInstance;
        ToBinCode: Code[20];
        FromBinCode: Code[20];
    begin
        singleInstance.GetWarehouseShipmentLine(WarehouseShipmentLine);
        SingleInstance.GetToPickBin(ToBinCode);
        SingleInstance.GetFromPickBin(FromBinCode);
        if ToBinCode <> TempWhseActivLine."Bin Code" then begin
            TempWhseActivLine."Bin Code" := FromBinCode;
            //TempWhseActivLine.Quantity := WarehouseShipmentLine."Qty. Outstanding";
            //TempWhseActivLine."Qty. (Base)" := WarehouseShipmentLine."Qty. Outstanding (Base)";
        end;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Create Pick", OnBeforeGetBinContent, '', false, false)]
    local procedure OnBeforeGetBinContent(var TempBinContent: Record "Bin Content" temporary; ItemNo: Code[20]; VariantCode: Code[10]; UnitofMeasureCode: Code[10]; LocationCode: Code[10]; ToBinCode: Code[20]; CrossDock: Boolean; IsMovementWorksheet: Boolean; WhseItemTrkgExists: Boolean; BreakbulkBins: Boolean; SmallerUOMBins: Boolean; WhseItemTrackingSetup: Record "Item Tracking Setup"; TotalQtytoPick: Decimal; TotalQtytoPickBase: Decimal; var Result: Boolean; var IsHandled: Boolean)
    var
        BinContent: Record "Bin Content";
        TempWhseActivLine: Record "Warehouse Activity Line" temporary;
        SingleInstance: Codeunit SingleInstance;
        AvailableQtytoPickBase: Decimal;
        PreBinQtyBase: Decimal;
        QtyMoreThanRequired: boolean;
        PickBin: Code[20];
    begin
        singleInstance.SetToPickBin(ToBinCode);
        Result := TempBinContent.GetBinContent(ItemNo, VariantCode, UnitofMeasureCode, LocationCode, ToBinCode, CrossDock, IsMovementWorksheet, WhseItemTrkgExists, WhseItemTrackingSetup);
        isHandled := true;
        QtyMoreThanRequired := true;
        singleInstance.ClearFromPickBin();
        BinContent.Reset();
        BinContent.CopyFilters(TempBinContent);
        if binContent.FindSet() then
            repeat
                AvailableQtytoPickBase := CalcQtyToPickBase(BinContent, TempWhseActivLine);
                if AvailableQtytoPickBase <= TotalQtytoPickBase then QtyMoreThanRequired := false;
                if (TotalQtytoPickBase <= AvailableQtytoPickBase) and ((PreBinQtyBase >= AvailableQtytoPickBase) or (PreBinQtyBase = 0)) then begin
                    PreBinQtyBase := AvailableQtytoPickBase;
                    PickBin := BinContent."Bin Code";
                end;
            until BinContent.Next() = 0;
        if not QtyMoreThanRequired then
            if PickBin <> '' then begin
                TempBinContent.SetRange("Bin Code", PickBin);
                TempBinContent.FindSet();
                singleInstance.SetFromPickBin(PickBin);
            end;
    end;

    [EventSubscriber(ObjectType::Report, Report::"Whse.-Shipment - Create Pick", OnAfterGetRecordWarehouseShipmentLineOnBeforeCreatePickTempLine, '', false, false)]
    local procedure OnAfterGetRecordWarehouseShipmentLineOnBeforeCreatePickTempLine(var WarehouseShipmentLine: Record "Warehouse Shipment Line")
    var
        SingleInstance: Codeunit SingleInstance;
    begin
        SingleInstance.SetWarehouseShipmentLine(WarehouseShipmentLine);
    end;

    local procedure CalcQtyToPickBase(var BinContent: Record "Bin Content"; var TempWhseActivLine: Record "Warehouse Activity Line" temporary): Decimal
    var
        WhseEntry: Record "Warehouse Entry";
        WhseActivLine: Record "Warehouse Activity Line";
        WhseJournalLine: Record "Warehouse Journal Line";
        QtyPlaced: Decimal;
        QtyTaken: Decimal;
    begin
        WhseEntry.SetCurrentKey("Item No.", "Bin Code", "Location Code", "Variant Code", "Unit of Measure Code", "Lot No.", "Serial No.");
        WhseEntry.SetRange("Location Code", BinContent."Location Code");
        WhseEntry.SetRange("Bin Code", BinContent."Bin Code");
        WhseEntry.SetRange("Item No.", BinContent."Item No.");
        WhseEntry.SetRange("Variant Code", BinContent."Variant Code");
        WhseEntry.SetRange("Unit of Measure Code", BinContent."Unit of Measure Code");
        WhseEntry.SetTrackingFilterFromBinContent(BinContent);
        WhseEntry.CalcSums("Qty. (Base)");
        WhseActivLine.SetCurrentKey("Item No.", "Bin Code", "Location Code", "Action Type", "Variant Code", "Unit of Measure Code", "Breakbulk No.", "Activity Type", "Lot No.", "Serial No.");
        WhseActivLine.SetRange("Location Code", BinContent."Location Code");
        WhseActivLine.SetRange("Action Type", WhseActivLine."Action Type"::Take);
        WhseActivLine.SetRange("Bin Code", BinContent."Bin Code");
        WhseActivLine.SetRange("Item No.", BinContent."Item No.");
        WhseActivLine.SetRange("Variant Code", BinContent."Variant Code");
        WhseActivLine.SetRange("Unit of Measure Code", BinContent."Unit of Measure Code");
        WhseActivLine.SetTrackingFilterFromBinContent(BinContent);
        WhseActivLine.CalcSums("Qty. Outstanding (Base)");
        QtyTaken := WhseActivLine."Qty. Outstanding (Base)";
        TempWhseActivLine.Copy(WhseActivLine);
        TempWhseActivLine.CalcSums("Qty. Outstanding (Base)");
        QtyTaken += TempWhseActivLine."Qty. Outstanding (Base)";
        TempWhseActivLine.SetRange("Action Type", WhseActivLine."Action Type"::Place);
        TempWhseActivLine.CalcSums("Qty. Outstanding (Base)");
        QtyPlaced := TempWhseActivLine."Qty. Outstanding (Base)";
        TempWhseActivLine.Reset();
        WhseJournalLine.SetCurrentKey("Item No.", "From Bin Code", "Location Code", "Entry Type", "Variant Code", "Unit of Measure Code", "Lot No.", "Serial No.");
        WhseJournalLine.SetRange("Location Code", BinContent."Location Code");
        WhseJournalLine.SetRange("From Bin Code", BinContent."Bin Code");
        WhseJournalLine.SetRange("Item No.", BinContent."Item No.");
        WhseJournalLine.SetRange("Variant Code", BinContent."Variant Code");
        WhseJournalLine.SetRange("Unit of Measure Code", BinContent."Unit of Measure Code");
        WhseJournalLine.SetTrackingFilterFromBinContent(BinContent);
        WhseJournalLine.CalcSums("Qty. (Absolute, Base)");
        exit(WhseEntry."Qty. (Base)" + WhseJournalLine."Qty. (Absolute, Base)" + QtyPlaced - QtyTaken);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Post", OnAfterPostSalesDoc, '', false, false)]
    local procedure OnAfterPostSalesDoc(var SalesHeader: Record "Sales Header"; var GenJnlPostLine: Codeunit "Gen. Jnl.-Post Line"; SalesShptHdrNo: Code[20]; RetRcpHdrNo: Code[20]; SalesInvHdrNo: Code[20]; SalesCrMemoHdrNo: Code[20]; CommitIsSuppressed: Boolean; InvtPickPutaway: Boolean; var CustLedgerEntry: Record "Cust. Ledger Entry"; WhseShip: Boolean; WhseReceiv: Boolean; PreviewMode: Boolean)
    var
        SalesShipmentHeader: Record "Sales Shipment Header";
        SalesShipmentLines: Record "Sales Shipment Line";
        RecRef: RecordRef;
        RecRef2: RecordRef;
    begin
        if SalesShptHdrNo <> '' then begin
            SalesShipmentHeader.Reset();
            SalesShipmentHeader.SetRange("No.", SalesShptHdrNo);
            if SalesShipmentHeader.FindFirst() then begin
                //Clear(RecRef);
                // RecRef.GetTable(SalesShipmentHeader);
                // Report.Print(50104, '', '', RecRef);

                // Clear(RecRef2);
                // RecRef2.GetTable(SalesShipmentHeader);
                //Report.Print(50109, '', '', RecRef2);
                report.Run(50104, false, true, SalesShipmentHeader);

                SalesShipmentLines.Reset();
                SalesShipmentLines.SetRange("Document No.", SalesShipmentHeader."No.");
                SalesShipmentLines.SetRange(Type, SalesShipmentLines.Type::Item);
                SalesShipmentLines.SetRange("Certificate of Conformance", true);
                If SalesShipmentLines.FindFirst() then
                    if Confirm('Do you want to print the next report?') then
                        report.Run(50109, false, true, SalesShipmentHeader);

            end;
        end;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Post", OnBeforePostSalesDoc, '', false, false)]
    local procedure OnBeforePostSalesDoc(var SalesHeader: Record "Sales Header"; CommitIsSuppressed: Boolean; PreviewMode: Boolean; var HideProgressWindow: Boolean; var IsHandled: Boolean; var CalledBy: Integer)
    begin
        if SalesHeader.Ship then begin
            if SalesHeader."Special Order Work" and Not SalesHeader."Special Order Work Completed" then
                Error('Special Order Work is required, but it is not completed.');
            if SalesHeader."Special Shipping Work" and not SalesHeader."Special Shipping Completed" then
                Error('Special Shipping Work is required, but it is not completed.');
        end;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Post (Yes/No)", OnAfterConfirmPost, '', false, false)]
    local procedure OnAfterConfirmPost(var SalesHeader: Record "Sales Header")
    begin
        if SalesHeader.Ship then begin
            if SalesHeader."Special Order Work" and Not SalesHeader."Special Order Work Completed" then
                Error('Special Order Work is required, but it is not completed.');
            if SalesHeader."Special Shipping Work" and not SalesHeader."Special Shipping Completed" then
                Error('Special Shipping Work is required, but it is not completed.');
        end;
    end;


    [EventSubscriber(ObjectType::Page, page::"Sales Order", OnBeforeValidateShipToOptions, '', false, false)]
    local procedure OnBeforeValidateShipToOptions(var SalesHeader: Record "Sales Header"; ShipToOptions: Option "Default (Sell-to Address)","Alternate Shipping Address","Custom Address"; var IsHandled: Boolean)
    begin
        IF NOT SalesHeader."EC Order" THEN begin
            if ShipToOptions = 2 then
                Error('custom address is not allowed');
        END;
    end;

    [EventSubscriber(ObjectType::Page, page::"Sales Quote", OnBeforeValidateShipToOptions, '', false, false)]
    local procedure OnBeforeValidateShipToOptionsQuote(var SalesHeader: Record "Sales Header"; ShipToOptions: Option "Default (Sell-to Address)","Alternate Shipping Address","Custom Address"; var IsHandled: Boolean)
    begin
        IF NOT SalesHeader."EC Order" THEN begin
            if ShipToOptions = 2 then
                Error('custom address is not allowed');
        END;
    end;


    [EventSubscriber(ObjectType::Report, Report::"Copy Sales Document", OnAfterValidateIncludeHeader, '', false, false)]
    local procedure OnAfterValidateIncludeHeader(var IncludeHeader: Boolean; var RecalculateLines: Boolean)
    begin
        IncludeHeader := true;
        RecalculateLines := false;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Document Mgt.", 'OnAfterCopySalesHeaderDone', '', false, false)]
    local procedure OnAfterCopySalesHeaderDone(var ToSalesHeader: Record "Sales Header"; OldSalesHeader: Record "Sales Header"; FromSalesHeader: Record "Sales Header"; FromSalesShipmentHeader: Record "Sales Shipment Header"; FromSalesInvoiceHeader: Record "Sales Invoice Header"; FromReturnReceiptHeader: Record "Return Receipt Header"; FromSalesCrMemoHeader: Record "Sales Cr.Memo Header"; FromSalesHeaderArchive: Record "Sales Header Archive"; FromDocType: Enum "Sales Document Type From")
    var
        Paymentterms: Record "Payment Terms";
        salesandrecievablesetup: Record "Sales & Receivables Setup";
    begin
        if (ToSalesHeader."Document Type" = ToSalesHeader."Document Type"::Order) or (ToSalesHeader."Document Type" = ToSalesHeader."Document Type"::Quote) then begin
            ToSalesHeader."Order Date" := Today;
            ToSalesHeader."Document Date" := Today;
            Paymentterms.Get((ToSalesHeader."Payment Terms Code"));
            ToSalesHeader."Due Date" := CalcDate(Paymentterms."Due Date Calculation", Today);
            ToSalesHeader."Assigned User ID" := UserId;
        end;
        salesandrecievablesetup.Get();
        if (FromDocType = FromDocType::Quote) and (ToSalesHeader."Document Type" = ToSalesHeader."Document Type"::Quote) then begin
            tosalesheader."Quote Valid Until Date" := CalcDate(salesandrecievablesetup."Quote Validity Calculation", Today());
            tosalesheader."Shipment Date" := today;
        end;
        if (FromSalesHeader."Document Type" = FromSalesHeader."Document Type"::Quote) and (ToSalesHeader."Document Type" = ToSalesHeader."Document Type"::Order) then begin
            tosalesheader."Quote No." := FromSalesHeader."No.";
            tosalesheader."Quote Accepted Date" := today;
        end;

    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Document Mgt.", 'OnCopySalesDocUpdateHeaderOnBeforeUpdateCustLedgerEntry', '', false, false)]
    local procedure OnCopySalesDocUpdateHeaderOnBeforeUpdateCustLedgerEntry(var ToSalesHeader: Record "Sales Header"; FromDocType: Option; FromDocNo: Code[20]; OldSalesHeader: Record "Sales Header")
    begin
        if (FromDocType = 0) and (ToSalesHeader."Document Type" = ToSalesHeader."Document Type"::Order) then
            ToSalesHeader."Quote No." := FromDocNo;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Line", 'OnValidateNoOnCopyFromTempSalesLine', '', false, false)]
    local procedure OnValidateNoOnCopyFromTempSalesLine(var SalesLine: Record "Sales Line"; var TempSalesLine: Record "Sales Line" temporary; xSalesLine: Record "Sales Line"; CurrentFieldNo: Integer)
    begin
        if SalesLine.Type = SalesLine.Type::Item then
            SalesLine."Ship-to PO No." := TempSalesLine."Ship-to PO No.";
    end;


    [EventSubscriber(ObjectType::Table, Database::"Sales Shipment Line", 'OnBeforeInsertInvLineFromShptLine', '', false, false)]
    local procedure OnBeforeInsertInvLineFromShptLine(var SalesShptLine: Record "Sales Shipment Line"; var SalesLine: Record "Sales Line"; SalesOrderLine: Record "Sales Line"; var IsHandled: Boolean; var TransferOldExtTextLines: Codeunit "Transfer Old Ext. Text Lines")
    var
        SalesShipmentHeader: Record "Sales Shipment Header";
    begin
        SalesShipmentHeader.Get(SalesShptLine."Document No.");
        SalesLine."Package Tracking No." := SalesShipmentHeader."Shipping Agent Code" + ' ' + SalesShipmentHeader."Package Tracking No.";
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Item Templ. Mgt.", 'OnApplyTemplateOnBeforeItemModify', '', false, false)]
    local procedure OnApplyTemplateOnBeforeItemModify(var Item: Record Item; ItemTempl: Record "Item Templ."; var IsHandled: Boolean; UpdateExistingValues: Boolean)
    begin
        Item."Special Product" := ItemTempl."Special Product";
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Header", OnBeforeConfirmSellToContactNoChange, '', false, false)]
    local procedure OnBeforeConfirmSellToContactNoChange(var SalesHeader: Record "Sales Header"; var xSalesHeader: Record "Sales Header"; CurrentFieldNo: Integer; var Confirmed: Boolean; var IsHandled: Boolean)
    begin
        IsHandled := true;
        Confirmed := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Header", OnBeforeConfirmbillToContactNoChange, '', false, false)]
    local procedure OnBeforeConfirmBillToContactNoChange(var SalesHeader: Record "Sales Header"; var xSalesHeader: Record "Sales Header"; CurrentFieldNo: Integer; var Confirmed: Boolean; var IsHandled: Boolean)
    begin
        IsHandled := true;
        Confirmed := false;
    end;

    [EventSubscriber(ObjectType::Report, Report::"Whse.-Shipment - Create Pick", OnAfterOpenPage, '', false, false)]
    local procedure OnAfterOpenPage(var DoNotFillQtytoHandle: Boolean)
    begin
        DoNotFillQtytoHandle := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Release Sales Document", OnBeforeReleaseSalesDoc, '', false, false)]
    local procedure "Release Sales Document_OnBeforeReleaseSalesDoc"(var SalesHeader: Record "Sales Header"; PreviewMode: Boolean; var IsHandled: Boolean; var SkipCheckReleaseRestrictions: Boolean; SkipWhseRequestOperations: Boolean)
    begin
        //if SalesHeader."Document Type" = SalesHeader."Document Type"::Order &SalesHeader."Document Type" = SalesHeader."Document Type"::Quote then begin
        if (SalesHeader."Document Type" = SalesHeader."Document Type"::Order) or (SalesHeader."Document Type" = SalesHeader."Document Type"::Quote) then begin
            if SalesHeader."Shortcut Dimension 1 Code" = '' then
                Error('Industry Code is missing.');
        end;
    end;

    /// <summary>
    /// Make Order. OnBeforeOnRun has no IsHandled parameter, so an error is the way to stop the
    /// conversion - it rolls the whole thing back, which is what we want.
    /// </summary>
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Quote to Order", 'OnBeforeOnRun', '', false, false)]
    local procedure OnBeforeMakeOrderCheckQuoteNotExpired(var SalesHeader: Record "Sales Header")
    begin
        CheckQuoteNotExpired(SalesHeader);
    end;

    /// <summary>
    /// Copy Document. Only relevant when the source is a quote - copying from an order, invoice or
    /// archived document is left alone.
    ///
    /// FromDocumentType is published as an Option, so it is compared against the enum's ordinal
    /// rather than hard coding a number, which would break if Microsoft reorders the enum.
    /// </summary>
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Document Mgt.", 'OnBeforeCopySalesDocument', '', false, false)]
    local procedure OnBeforeCopySalesDocumentCheckQuoteNotExpired(FromDocumentType: Option; FromDocumentNo: Code[20]; var ToSalesHeader: Record "Sales Header"; var IsHandled: Boolean)
    var
        FromSalesHeader: Record "Sales Header";
    begin
        if IsHandled then
            exit;
        if ToSalesHeader."Document Type" <> ToSalesHeader."Document Type"::Order then
            exit;
        if FromDocumentNo = '' then
            exit;
        if FromDocumentType <> Enum::"Sales Document Type From"::Quote.AsInteger() then
            exit;

        if not FromSalesHeader.Get(FromSalesHeader."Document Type"::Quote, FromDocumentNo) then
            exit;

        CheckQuoteNotExpired(FromSalesHeader);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Release Sales Document", OnAfterManualReleaseSalesDoc, '', false, false)]
    local procedure OnAfterManualReleaseSalesDoc(var SalesHeader: Record "Sales Header"; PreviewMode: Boolean)
    var
        salesheaderrec: Record "Sales Header";
    begin
        if SalesHeader."Quote No." <> '' then begin
            salesheaderrec.SetRange("Document Type", salesheaderrec."Document Type"::Quote);
            salesheaderrec.SetRange("No.", SalesHeader."Quote No.");
            if salesheaderrec.FindFirst() then begin
                salesheaderrec."Quote Accepted" := true;
                salesheaderrec."Quote Accepted Date" := Today();
                salesheaderrec.Modify();
            end
        end;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Quote to Order", OnBeforeModifySalesOrderHeader, '', false, false)]
    local procedure OnBeforeModifySalesOrderHeader(var SalesOrderHeader: Record "Sales Header"; SalesQuoteHeader: Record "Sales Header")
    var
        salesorderheaderrec: Record "Sales Header";
    begin
        salesorderheader."Order Date" := Today();

    end;

    // [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Quote to Order", OnBeforeArchiveSalesQuote, '', false, false)]
    // local procedure OnBeforeArchiveSalesQuote(var SalesQuoteHeader: Record "Sales Header"; var SalesOrderHeader: Record "Sales Header"; var IsHandled: Boolean)
    // begin
    //     salesquoteheader."Quote Accepted" := true;
    //     salesquoteheader."Quote Accepted Date" := Today();
    // end;
    /// <summary>
    /// The rule, as agreed with the client:
    ///   valid-to date BEFORE today            -> expired, show the error
    ///   valid-to date EQUAL TO or AFTER today -> still valid, no error
    /// So the date itself is the last valid day - a quote valid to today is still good today.
    ///
    /// A blank date means the quote never expires and is left alone.
    /// </summary>
    procedure CheckQuoteNotExpired(var SalesHeader: Record "Sales Header")
    begin
        if SalesHeader."Document Type" <> SalesHeader."Document Type"::Quote then
            exit;
        if SalesHeader."Quote Valid Until Date" = 0D then
            exit;
        if SalesHeader."Quote Valid Until Date" >= ReferenceDate() then
            exit;

        Error(QuoteExpiredErr);
    end;

    /// <summary>
    /// The single place that decides what "now" means for the expiry test.
    /// The client asked for the real calendar date, so this is Today() rather than WorkDate() -
    /// a stale working date must not let an expired quote through.
    /// </summary>
    local procedure ReferenceDate(): Date
    begin
        exit(Today());
    end;


    var
        RequisitionIsHandled: Boolean;
        QuoteExpiredErr: Label 'Sales quote is expired.';

}
