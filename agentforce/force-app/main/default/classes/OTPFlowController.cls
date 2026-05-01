public with sharing class OTPFlowController {
    private static final String ACCOUNT_SID = 'AC55b765f1417a7de2b339732d02114292'; 
    private static final String AUTH_TOKEN = '333f3e6c11e536ccd02b33f36074f77e';
    private static final String FROM_NUMBER = '+16626323030';

    public class OTPRequest {
        @InvocableVariable(label='Phone Number' required=true)
        public String phoneNumber;
    }

    public class OTPResponse {
        @InvocableVariable(label='OTP' description='Generated OTP sent to phone' required=false)
        public String otp;
    }

    @InvocableMethod(label='Send OTP via Twilio' description='Sends a 6-digit OTP to a specific phone number.')
    public static List<OTPResponse> sendOTPFlow(List<OTPRequest> requests) {
        List<OTPResponse> results = new List<OTPResponse>();

        for (OTPRequest req : requests) {
            OTPResponse resp = new OTPResponse();

            String otp = String.valueOf(Math.floor(Math.random() * 900000 + 100000).intValue());

            Http http = new Http();
            HttpRequest request = new HttpRequest();
            request.setEndpoint('https://api.twilio.com/2010-04-01/Accounts/' + ACCOUNT_SID + '/Messages.json');
            request.setMethod('POST');

            String authString = ACCOUNT_SID + ':' + AUTH_TOKEN;
            request.setHeader('Authorization', 'Basic ' + EncodingUtil.base64Encode(Blob.valueOf(authString)));
            request.setHeader('Content-Type', 'application/x-www-form-urlencoded');

            String payload = 'To=' + EncodingUtil.urlEncode('+91'+ req.phoneNumber, 'UTF-8') + 
                             '&From=' + EncodingUtil.urlEncode(FROM_NUMBER, 'UTF-8') + 
                             '&Body=' + EncodingUtil.urlEncode('Your Concretio Bank OTP is: ' + otp, 'UTF-8');
            request.setBody(payload);

            try {
                HttpResponse response = http.send(request);
                resp.otp = response.getStatusCode() == 201 ? otp : 'ERROR: ' + response.getStatus();
            } catch (Exception e) {
                resp.otp = 'ERROR: ' + e.getMessage();
            }

            results.add(resp);
        }

        return results;
    }
}