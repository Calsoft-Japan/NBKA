namespace NBKA.NBKA;

using Microsoft.Sales.Archive;

pageextension 50121 SalesOrderArchiveSubformExt extends "Sales Order Archive Subform"
{
    layout
    {
        addafter("No.")
        {
            field("Sell-to Customer Name"; Rec."Sell-to Customer Name")
            {
                ApplicationArea = All;
                ToolTip = 'Specifies the name of the customer.';
            }
        }
        addafter(Description)
        {
            field("P/N"; Rec."P/N")
            {
                ApplicationArea = All;
            }
        }
        addlast(Control1)
        {
            field("Shipping Date"; Rec."Shipping Date")
            {
                ApplicationArea = All;
            }
            field("Ship-to PO No."; Rec."Ship-to PO No.")
            {
                ApplicationArea = All;
                ToolTip = 'End user''s PO number';
            }
        }
    }
}
