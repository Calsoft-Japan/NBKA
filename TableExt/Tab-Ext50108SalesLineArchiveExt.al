namespace NBKA.NBKA;

using Microsoft.Sales.Archive;
using Microsoft.Sales.Customer;

tableextension 50108 "SalesLineArchiveExt" extends "Sales Line Archive"
{
    fields
    {
        field(50100; "Sell-to Customer Name"; Text[100])
        {
            CalcFormula = lookup(Customer.Name where("No." = field("Sell-to Customer No.")));
            Caption = 'Sell-to Customer Name';
            ToolTip = 'Specifies the name of the customer.';
            Editable = false;
            FieldClass = FlowField;
        }
        field(50001; "P/N"; Code[50])
        {
            Caption = 'P/N';
            DataClassification = CustomerContent;
        }
        field(50015; "Shipping Date"; Date)
        {
            Caption = 'Shipping Date';
            DataClassification = ToBeClassified;
        }
        field(50017; "Ship-to PO No."; Code[100])
        {
            Caption = 'Ship-to PO No.';
            DataClassification = ToBeClassified;
            ToolTip = 'End user''s PO number';

        }
    }
}
