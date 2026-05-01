public with sharing class GetFinancialAccountTransactions {

    public class TransactionRequest {
        @InvocableVariable(label='Customer Email' description='Email address of the customer' required=false)
        public String customerEmail;
        @InvocableVariable(label='Customer Phone' description='Phone number of the customer' required=false)
        public String customerPhone;
        @InvocableVariable(label='Number of Transactions' description='Max transactions to return (default 5)' required=false)
        public Integer numberOfTransactions;
    }

    public class TransactionResponse {
        @InvocableVariable(label='Transactions' description='Serialized transaction JSON string' required=false)
        public String transactions;
    }

    @InvocableMethod(
        label='Get Financial Account Transactions Apex'
        description='Returns recent transactions for a customer identified by email or phone.'
        category='Financial Services'
    )
    public static List<TransactionResponse> getTransactions(List<TransactionRequest> requests) {
        List<TransactionResponse> responses = new List<TransactionResponse>();

        for (TransactionRequest req : requests) {
            TransactionResponse resp = new TransactionResponse();

            Boolean hasEmail = String.isNotBlank(req.customerEmail);
            Boolean hasPhone = String.isNotBlank(req.customerPhone);

            if (!hasEmail && !hasPhone) {
                resp.transactions = '';
                responses.add(resp);
                continue;
            }

            Integer limitCount = (req.numberOfTransactions != null && req.numberOfTransactions > 0)
                ? req.numberOfTransactions : 5;

            // Step 1: Account
            List<Account> accounts = new List<Account>();
            if (hasEmail && hasPhone) {
                accounts = [SELECT Id FROM Account WHERE (PersonEmail = :req.customerEmail) OR (Phone = :req.customerPhone) LIMIT 1];
            } else if (hasEmail) {
                accounts = [SELECT Id FROM Account WHERE PersonEmail = :req.customerEmail LIMIT 1];
            } else {
                accounts = [SELECT Id FROM Account WHERE Phone = :req.customerPhone LIMIT 1];
            }

            if (accounts.isEmpty()) {
                resp.transactions = '';
                responses.add(resp);
                continue;
            }

            // Step 2: FinancialAccount
            List<FinancialAccount> finAccounts = [
                SELECT Id
                FROM FinancialAccount
                WHERE account__c = :accounts[0].Id
                LIMIT 1
            ];

            if (finAccounts.isEmpty()) {
                resp.transactions = '';
                responses.add(resp);
                continue;
            }

            // Step 3: Transactions
            List<FinancialAccountTransaction> txns = [
                SELECT Id, Amount, Description, Name, Status,
                       TransactionCode, TransactionDate, TransactionIdentifier, Type
                FROM FinancialAccountTransaction
                WHERE FinancialAccountId = :finAccounts[0].Id
                ORDER BY TransactionDate DESC
                LIMIT :limitCount
            ];

            resp.transactions = txns.isEmpty() ? '' : JSON.serialize(txns);
            responses.add(resp);
        }

        return responses;
    }
}