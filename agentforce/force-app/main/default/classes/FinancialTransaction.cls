@JsonAccess(serializable='always' deserializable='always')
global class FinancialTransaction {
    @InvocableVariable
    global String txnId;

    @InvocableVariable
    global Decimal amount;

    @InvocableVariable
    global String description;

    @InvocableVariable
    global String name;

    @InvocableVariable
    global String status;

    @InvocableVariable
    global String transactionCode;

    @InvocableVariable
    global Datetime transactionDate;

    @InvocableVariable
    global String transactionIdentifier;

    @InvocableVariable
    global String type;
}