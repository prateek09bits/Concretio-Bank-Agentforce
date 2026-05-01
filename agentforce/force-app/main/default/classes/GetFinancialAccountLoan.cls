public without sharing class GetFinancialAccountLoan {

    public class FlowInput {
        @InvocableVariable(label='Customer Email' required=false)
        public String customerEmail;

        @InvocableVariable(label='Customer Phone' required=false)
        public String customerPhone;
    }

    public class FlowOutput {
        @InvocableVariable(label='Financial Account Map as String')
        public String financialAccountMapString;
    }

    @InvocableMethod(
        label='Get Financial Account Loan'
        description='Dynamically retrieves ALL fields of Loan type Financial Accounts and returns Map<Id, String> for Prompt Builder.'
        category='Financial'
    )
    public static List<FlowOutput> getFinancialAccounts(List<FlowInput> inputs) {
        List<FlowOutput> outputs = new List<FlowOutput>();

        // Step 1: Dynamically describe FinancialAccount — get ALL field API names
        Set<String> allFieldNames = getAllFields('FinancialAccount');
        String fieldList = String.join(new List<String>(allFieldNames), ', ');

        for (FlowInput input : inputs) {
            FlowOutput output = new FlowOutput();

            // Step 2: Find Account by Email OR Phone
            List<Account> matchedAccounts = findAccount(input.customerEmail, input.customerPhone);

            if (matchedAccounts.isEmpty()) {
                output.financialAccountMapString = '{}';
                outputs.add(output);
                continue;
            }

            Id accountId = matchedAccounts[0].Id;

            // Step 3: Dynamic SOQL — retrieve ALL fields for Loan type
            String query = 'SELECT ' + fieldList
                         + ' FROM FinancialAccount'
                         + ' WHERE Account__c = :accountId'
                         + ' AND Type = \'Loan\'';

            List<SObject> financialAccounts = Database.query(query);

            // Step 4: Build Map<Id, String> — Id -> field key=value pairs
            Map<Id, String> resultMap = new Map<Id, String>();

            for (SObject fa : financialAccounts) {
                Id recordId     = (Id) fa.get('Id');
                String recordStr = convertSObjectToString(fa);
                resultMap.put(recordId, recordStr);
            }

            // Step 5: Serialize the Map<Id, String> into a readable string for Prompt Builder
            output.financialAccountMapString = serializeMap(resultMap);
            outputs.add(output);
        }

        return outputs;
    }

    // ─────────────────────────────────────────────────────────────────────
    // Describe object dynamically — returns Set<String> of all field names
    // ─────────────────────────────────────────────────────────────────────
    private static Set<String> getAllFields(String objectName) {
        Set<String> fieldNames = new Set<String>();

        Schema.SObjectType sObjectType = Schema.getGlobalDescribe().get(objectName);
        if (sObjectType == null) return fieldNames;

        // fields.getMap() → Map<String, Schema.SObjectField> of every field on the object
        Map<String, Schema.SObjectField> fieldMap = sObjectType.getDescribe().fields.getMap();

        for (String fieldName : fieldMap.keySet()) {
            Schema.DescribeFieldResult fieldDescribe = fieldMap.get(fieldName).getDescribe();

            // Only include accessible, non-compound fields
            if (fieldDescribe.isAccessible()) {
                fieldNames.add(fieldName);
            }
        }

        return fieldNames;
    }

    // ──────────────────────────────────────────────────────────────────────
    // Convert single SObject → "field = value | field = value" string
    // Uses getPopulatedFieldsAsMap() — no field name hardcoding needed
    // ──────────────────────────────────────────────────────────────────────
    private static String convertSObjectToString(SObject record) {
        // getPopulatedFieldsAsMap() → Map<String, Object> of queried fields with values
        Map<String, Object> fieldValueMap = record.getPopulatedFieldsAsMap();

        List<String> parts = new List<String>();

        for (String fieldName : fieldValueMap.keySet()) {
            Object fieldValue = fieldValueMap.get(fieldName);
            String valueStr  = fieldValue != null ? String.valueOf(fieldValue) : 'null';
            parts.add(fieldName + ' = ' + valueStr);
        }

        return String.join(parts, ' | ');
    }

    // ──────────────────────────────────────────────────────────────────────
    // Serialize Map<Id, String> into a human-readable block for Prompt Builder
    // Output format:
    //   [Record 1] Id: 001xx → Name = Home Loan | Balance = 25000 | ...
    //   [Record 2] Id: 001yy → Name = Car Loan  | Balance = 12000 | ...
    // ──────────────────────────────────────────────────────────────────────
    private static String serializeMap(Map<Id, String> resultMap) {
        if (resultMap.isEmpty()) return 'No Loan Financial Accounts found.';

        List<String> entries = new List<String>();
        Integer counter = 1;

        for (Id recordId : resultMap.keySet()) {
            String entry = '[Record ' + counter + '] Id: ' + recordId
                         + ' → ' + resultMap.get(recordId);
            entries.add(entry);
            counter++;
        }

        return String.join(entries, '\n');
    }

    // ─────────────────────────────────────────────────────────────
    // Find Account by Email OR Phone — mirrors original Flow logic
    // Filter: (Email = X AND Email != null) OR (Phone = X AND Phone != null)
    // ─────────────────────────────────────────────────────────────
    private static List<Account> findAccount(String customerEmail, String customerPhone) {
        if (String.isNotBlank(customerEmail) && String.isNotBlank(customerPhone)) {
            return [
                SELECT Id FROM Account
                WHERE (PersonEmail = :customerEmail AND PersonEmail != null)
                   OR (Phone = :customerPhone AND Phone != null)
                LIMIT 1
            ];
        } else if (String.isNotBlank(customerEmail)) {
            return [
                SELECT Id FROM Account
                WHERE PersonEmail = :customerEmail
                  AND PersonEmail != null
                LIMIT 1
            ];
        } else if (String.isNotBlank(customerPhone)) {
            return [
                SELECT Id FROM Account
                WHERE Phone = :customerPhone
                  AND Phone != null
                LIMIT 1
            ];
        }
        return new List<Account>();
    }
}