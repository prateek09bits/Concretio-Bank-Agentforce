/**
 * @description       : 
 * @author            : ChangeMeIn@UserSettingsUnder.SFDoc
 * @group             : 
 * @last modified on  : 04-21-2026
 * @last modified by  : ChangeMeIn@UserSettingsUnder.SFDoc
**/
public class SObjectCollectionToString {

    public class FlowInput {
        @InvocableVariable(
            label='Record Collection'
            description='List of SObject records to convert to String'
            required=true
        )
        public List<SObject> records;
    }

    public class FlowOutput {
        @InvocableVariable(
            label='Records as String'
            description='String representation of all records in the collection'
        )
        public String result; // ✅ Changed from List<String> to String
    }

    @InvocableMethod(
        label='Convert Record Collection to String'
        description='Converts a List of SObject records to a formatted String output'
        category='Utility'
    )
    public static List<FlowOutput> convertToString(List<FlowInput> requests) {

        List<FlowOutput> results = new List<FlowOutput>();

        for (FlowInput req : requests) {

            FlowOutput output = new FlowOutput();

            if (req.records == null || req.records.isEmpty()) {
                output.result = 'No records found.'; // ✅ Assign directly to String
                results.add(output);
                continue;
            }

            String formattedOutput = '';
            Integer rowCount       = 1;

            for (SObject record : req.records) {

                Map<String, Object> fieldsMap = record.getPopulatedFieldsAsMap();

                formattedOutput += '---- Record ' + rowCount + ' ----\n';

                for (String fieldName : fieldsMap.keySet()) {
                    Object fieldValue = fieldsMap.get(fieldName);

                    if (!(fieldValue instanceof SObject)) {
                        formattedOutput += fieldName + ': ' + String.valueOf(fieldValue) + '\n';
                    }
                }

                formattedOutput += '\n';
                rowCount++;
            }

            output.result = formattedOutput; // ✅ Assign directly to String
            results.add(output);
        }

        return results;
    }
}