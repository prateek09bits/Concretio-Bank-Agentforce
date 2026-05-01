public without sharing class LoanTenureCalculator {

    public class Request {
        @InvocableVariable(required=true label='Record Id')
        public String recordId;

        @InvocableVariable(required=true label='Extension Months')
        public Integer extendTerm;
    }

    public class Response {
        @InvocableVariable(label='New Term (months)')
        public Integer newTerm;

        @InvocableVariable(label='New Monthly EMI')
        public Decimal newEmi;

        @InvocableVariable(label='New Total Outstanding Amount')
public Decimal newOutstandingAmount;
        @InvocableVariable(label='New Maturity Date')
        public Date newMaturityDate;
    }

    @InvocableMethod(label='Calculate Loan Tenure Extension')
    public static List<Response> calculate(List<Request> requests) {
        List<Response> responses = new List<Response>();

        for (Request req : requests) {
            Response res = new Response();

            // --- Guard: validate inputs ---
            if (String.isBlank(req.recordId) || req.extendTerm == null || req.extendTerm <= 0) {
                responses.add(res); // all fields null → Flow can check for nulls
                continue;
            }

            // --- Query ---
            FinancialAccount fa;
            try {
                fa = [
                    SELECT Id, Term, TotalOutstandingAmount,
                           InterestRate, AmountDue, MaturityDate
                    FROM FinancialAccount
                    WHERE Id = :(Id) req.recordId
                    LIMIT 1
                ];
            } catch (Exception e) {
                responses.add(res);
                continue;
            }

            // --- Validate required fields ---
            if (fa.Term == null || fa.TotalOutstandingAmount == null
                    || fa.InterestRate == null || fa.MaturityDate == null) {
                responses.add(res);
                continue;
            }

            // --- Calculations ---
            Integer n       = (Integer) fa.Term + req.extendTerm;  // new term in months
            Decimal P       = fa.TotalOutstandingAmount;
            Decimal annRate = fa.InterestRate;
            Decimal emi;

            if (annRate == 0) {
                emi = (P / n).setScale(2, RoundingMode.HALF_UP);
            } else {
                Decimal r = (annRate / 100) / 12;                  // monthly rate
                Decimal factor = Math.pow((Double)(1 + r), n);     // (1+r)^n
                emi = (P * r * factor / (factor - 1)).setScale(2, RoundingMode.HALF_UP);
            }

            // New maturity date = old maturity date + extension months
            Date newMaturity = fa.MaturityDate.addMonths(req.extendTerm);

            // --- Populate response ---
            res.newTerm        = n;
            res.newEmi         = emi;
            res.newOutstandingAmount = P.setScale(2, RoundingMode.HALF_UP);
            res.newMaturityDate = newMaturity;

            responses.add(res);
        }

        return responses;
    }
}