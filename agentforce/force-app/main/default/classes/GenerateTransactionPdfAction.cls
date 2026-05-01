/**
 * GenerateTransactionPdfAction
 * Invocable Action — Input: List<SObject> (FinancialAccountTransaction records)
 * Output: fileUrl (String) + contentVersionId (Id)
 */
public with sharing class GenerateTransactionPdfAction {

    /* ─────────────────────────────────────────────
       Input / Output wrappers for Flow
    ───────────────────────────────────────────── */
    public class ActionInput {
        @InvocableVariable(label='Transaction Records' description='Pass the record collection from your Flow Get element' required=true)
        public List<SObject> records;
    }

    public class ActionOutput {
        @InvocableVariable(label='Internal File URL' description='Requires Salesforce Login')
        public String fileUrl;

        @InvocableVariable(label='Public Download URL' description='Use this for Agentforce Chat / External Users')
        public String publicUrl;

        @InvocableVariable(label='ContentVersion Id' description='Id of the generated Salesforce File')
        public Id contentVersionId;
    }

    /* ─────────────────────────────────────────────
       Invocable entry point
    ───────────────────────────────────────────── */
    @InvocableMethod(
        label='Generate concret.io Transactions PDF'
        description='Builds a styled PDF from transaction records and creates a File (ContentVersion).'
        category='Financial Services'
    )
    public static List<ActionOutput> generate(List<ActionInput> inputs) {
        List<ActionOutput> outputs = new List<ActionOutput>();
        List<ContentVersion> cvsToInsert = new List<ContentVersion>();
        
        // Track which output corresponds to which ContentVersion for bulk mapping
        List<ActionOutput> pendingOutputs = new List<ActionOutput>();

        for (ActionInput inp : inputs) {
            ActionOutput out = new ActionOutput();
            outputs.add(out); // Maintain output list size relative to input list

            if (inp.records == null || inp.records.isEmpty()) {
                continue; // Skip if no records were passed from Flow
            }

            try {
                // 1. Derive date range from the flow records
                Date startDate = null;
                Date endDate   = null;
                for (SObject r : inp.records) {
                    // FIX: Use the new safeGetDate to handle both Date and Datetime fields safely
                    Date txDate = safeGetDate(r, 'TransactionDate');
                    
                    if (txDate != null) {
                        if (startDate == null || txDate < startDate) startDate = txDate;
                        if (endDate   == null || txDate > endDate)   endDate   = txDate;
                    }
                }

                // 2. Build perfectly well-formed HTML (Strict XML required for Blob.toPdf)
                String html = buildHtml(inp.records, startDate, endDate);

                // 3. Convert to PDF blob (Spring '26 native)
                Blob pdfBlob = Blob.toPdf(html);

                // 4. Prepare ContentVersion (Salesforce File) - DO NOT INSERT IN LOOP
                String fileName = 'Transactions_' 
                    + (startDate != null ? formatDate(startDate) : 'Start') 
                    + '_to_' 
                    + (endDate != null ? formatDate(endDate) : 'End') 
                    + '.pdf';

                ContentVersion cv = new ContentVersion();
                cv.Title          = fileName;
                cv.PathOnClient   = fileName; // Must include extension
                cv.VersionData    = pdfBlob;
                cv.IsMajorVersion = true;
                
                cvsToInsert.add(cv);
                pendingOutputs.add(out); // Track the wrapper to update it after DML

            } catch (Exception e) {
                System.debug(LoggingLevel.ERROR, '🔥 PDF Generation Error: ' + e.getMessage() + ' | ' + e.getStackTraceString());
                AuraHandledException ahe = new AuraHandledException('PDF Generation failed: ' + e.getMessage());
                ahe.setMessage('PDF Generation failed: ' + e.getMessage());
                throw ahe;
            }
        }

        // 5. Bulk Insert ContentVersions (Best Practice: One DML operation)
        // Note: Inserting ContentVersion automatically generates the ContentDocument
        if (!cvsToInsert.isEmpty()) {
            insert cvsToInsert;
            
            // NEW: Create Public Links (ContentDistribution) for the chat users
            List<ContentDistribution> distributionsToInsert = new List<ContentDistribution>();
            for (ContentVersion cv : cvsToInsert) {
                ContentDistribution cd = new ContentDistribution();
                cd.Name = cv.Title;
                cd.ContentVersionId = cv.Id;
                cd.PreferencesAllowViewInBrowser = true;
                cd.PreferencesAllowOriginalDownload = true;
                distributionsToInsert.add(cd);
            }
            insert distributionsToInsert;

            // We must query the distributions to get the auto-generated public URLs
            Map<Id, String> versionIdToPublicUrl = new Map<Id, String>();
            for (ContentDistribution cd : [SELECT ContentVersionId, DistributionPublicUrl FROM ContentDistribution WHERE Id IN :distributionsToInsert]) {
                versionIdToPublicUrl.put(cd.ContentVersionId, cd.DistributionPublicUrl);
            }

            // 6. Map generated Ids and URLs back to Flow outputs
            for (Integer i = 0; i < cvsToInsert.size(); i++) {
                Id cvId = cvsToInsert[i].Id;
                pendingOutputs[i].contentVersionId = cvId;
                pendingOutputs[i].fileUrl = '/sfc/servlet.shepherd/version/download/' + cvId;
                pendingOutputs[i].publicUrl = versionIdToPublicUrl.get(cvId); // This goes to Agentforce!
            }
        }

        return outputs;
    }

    /* ─────────────────────────────────────────────
       HTML builder (XML-Strict)
    ───────────────────────────────────────────── */
    @TestVisible
    private static String buildHtml(List<SObject> records, Date startDate, Date endDate) {
        String generatedOn = DateTime.now().format('MMMM d, yyyy  h:mm a');
        Integer rowCount   = records.size();

        Decimal totalCredits = 0;
        Decimal totalDebits  = 0;

        for (SObject r : records) {
            Decimal amt    = (Decimal) safeGet(r, 'Amount');
            String  txType = (String)  safeGet(r, 'Type');
            if (amt == null) amt = 0;
            if ('Credit'.equalsIgnoreCase(txType)) totalCredits += amt;
            else                                   totalDebits  += amt;
        }
        Decimal netBalance = totalCredits - totalDebits;

        // ── CSS ────────────────────────────────────────────────────────────
        String css = ''
            + '<style>'
            + '* { box-sizing:border-box; margin:0; padding:0; }'
            + 'body { font-family:Arial,Helvetica,sans-serif; font-size:11px;'
            + '       color:#1a1a2e; background:#fff; padding:28px 32px; }'
            + '.header { background:linear-gradient(135deg,#0052cc 0%,#0747a6 100%);'
            + '          color:#fff; border-radius:8px; padding:22px 28px; margin-bottom:20px; }'
            + '.header h1 { font-size:20px; font-weight:700; letter-spacing:.5px; }'
            + '.header .sub { font-size:11px; color:#e6fcff; margin-top:4px; }'
            + '.meta-row { display:flex; gap:16px; margin-bottom:20px; }'
            + '.meta-card { flex:1; border:1px solid #e2e8f0; border-radius:6px; padding:10px 14px; background:#f8fafc; }'
            + '.meta-card .label { font-size:9px; text-transform:uppercase; letter-spacing:.8px; color:#64748b; margin-bottom:3px; }'
            + '.meta-card .value { font-size:13px; font-weight:600; color:#0f3460; }'
            + '.summary-row { display:flex; gap:14px; margin-bottom:22px; }'
            + '.sum-card { flex:1; border-radius:7px; padding:12px 16px; text-align:center; }'
            + '.sum-card .s-label { font-size:9px; text-transform:uppercase; letter-spacing:.8px; margin-bottom:5px; }'
            + '.sum-card .s-val { font-size:15px; font-weight:700; }'
            + '.card-credits { background:#ecfdf5; border:1px solid #6ee7b7; color:#065f46; }'
            + '.card-debits  { background:#fef2f2; border:1px solid #fca5a5; color:#991b1b; }'
            + '.card-net-pos { background:#eff6ff; border:1px solid #93c5fd; color:#1e40af; }'
            + '.card-net-neg { background:#fdf4ff; border:1px solid #e879f9; color:#86198f; }'
            + 'table { width:100%; border-collapse:collapse; font-size:10px; }'
            + 'thead tr { background:#0052cc; color:#fff; }'
            + 'thead th { padding:9px 10px; text-align:left; font-weight:600; font-size:9px; text-transform:uppercase; letter-spacing:.6px; }'
            + 'tbody tr:nth-child(even) { background:#f1f5f9; }'
            + 'tbody tr:nth-child(odd)  { background:#ffffff; }'
            + 'tbody td { padding:8px 10px; border-bottom:1px solid #e2e8f0; vertical-align:middle; }'
            + '.amt { text-align:right; font-weight:600; }'
            + '.amt-credit { color:#065f46; }'
            + '.amt-debit  { color:#b91c1c; }'
            + '.footer { margin-top:24px; border-top:1px solid #e2e8f0; padding-top:10px; font-size:9px; color:#94a3b8; display:flex; justify-content:space-between; }'
            + '</style>';

        // ── Assemble HTML ──────────────────────────────────────────────────
        // NOTE: Strictly self-closing meta tag required for Apex PDF parser
        String html = '<!DOCTYPE html><html><head><meta charset="UTF-8" />' + css + '</head><body>';

        html += '<div class="header">'
             +    '<h1>concret.io Account Statement</h1>'
             +    '<div class="sub">Generated on: ' + generatedOn + '</div>'
             + '</div>';

        html += '<div class="meta-row">'
             +    metaCard('Period Start',        formatDate(startDate))
             +    metaCard('Period End',          formatDate(endDate))
             +    metaCard('Total Transactions',  String.valueOf(rowCount))
             + '</div>';

        String netClass = netBalance >= 0 ? 'card-net-pos' : 'card-net-neg';
        html += '<div class="summary-row">'
             +    sumCard('Total Credits', formatCurrency(totalCredits), 'card-credits')
             +    sumCard('Total Debits',  formatCurrency(totalDebits),  'card-debits')
             +    sumCard('Net Balance',   formatCurrency(netBalance),   netClass)
             + '</div>';

        html += '<table>'
             +    '<thead><tr>'
             +      '<th>#</th>'
             +      '<th>Tx ID</th>'
             +      '<th>Name</th>'
             +      '<th>Date</th>'
             +      '<th>Type</th>'
             +      '<th>Description</th>'
             +      '<th>Status</th>'
             +      '<th class="amt">Amount</th>'
             +    '</tr></thead>'
             +    '<tbody>';

        Integer rowNum = 1;
        for (SObject r : records) {
            String  txId     = safeStr(r, 'Id');
            String  txName   = safeStr(r, 'Name');
            
            // FIX: Also use safeGetDate here so the table rows don't crash
            String  txDate   = formatDate(safeGetDate(r, 'TransactionDate'));
            
            String  txType   = safeStr(r, 'Type');
            String  txDesc   = safeStr(r, 'Description');
            String  txStatus = safeStr(r, 'Status');
            Decimal txAmt    = (Decimal) safeGet(r, 'Amount');
            if (txAmt == null) txAmt = 0;

            String amtClass  = 'Credit'.equalsIgnoreCase(txType) ? 'amt-credit' : 'amt-debit';
            String shortId   = txId.length() > 6 ? txId.substring(txId.length() - 6) : txId;

            html += '<tr>'
                 +    '<td>' + rowNum + '</td>'
                 +    '<td><span style="font-family:monospace;font-size:9px;color:#475569;">...' + shortId + '</span></td>'
                 +    '<td><strong>' + escHtml(txName) + '</strong></td>'
                 +    '<td>' + escHtml(txDate) + '</td>'
                 +    '<td>' + escHtml(txType) + '</td>'
                 +    '<td style="max-width:180px;word-wrap:break-word;">' + escHtml(txDesc) + '</td>'
                 +    '<td>' + escHtml(txStatus) + '</td>'
                 +    '<td class="amt ' + amtClass + '">' + formatCurrency(txAmt) + '</td>'
                 + '</tr>';
            rowNum++;
        }

        html += '</tbody></table>';

        html += '<div class="footer">'
             +    '<span>concret.io &#8226; Confidential</span>'
             +    '<span>' + generatedOn + '</span>'
             + '</div>';

        html += '</body></html>';
        return html;
    }

    /* ─────────────────────────────────────────────
       Helpers
    ───────────────────────────────────────────── */
    
    // NEW FIX: Safely extracts Date values whether the field is Datetime or Date
    private static Date safeGetDate(SObject r, String field) {
        Object val = safeGet(r, field);
        if (val == null) return null;
        if (val instanceof Datetime) {
            return ((Datetime) val).date();
        } else if (val instanceof Date) {
            return (Date) val;
        }
        return null;
    }

    private static String metaCard(String lbl, String val) {
        return '<div class="meta-card">'
             +   '<div class="label">' + lbl + '</div>'
             +   '<div class="value">' + val + '</div>'
             + '</div>';
    }

    private static String sumCard(String lbl, String val, String css) {
        return '<div class="sum-card ' + css + '">'
             +   '<div class="s-label">' + lbl + '</div>'
             +   '<div class="s-val">'   + val + '</div>'
             + '</div>';
    }

    private static Object safeGet(SObject r, String field) {
        try { return r.get(field); } catch (Exception e) { return null; }
    }

    private static String safeStr(SObject r, String field) {
        Object v = safeGet(r, field);
        return v == null ? '' : String.valueOf(v);
    }

    private static String formatDate(Date d) {
        if (d == null) return 'N/A';
        return DateTime.newInstance(d, Time.newInstance(0,0,0,0)).format('MMM d, yyyy');
    }

    private static String formatCurrency(Decimal amt) {
        if (amt == null) return '$0.00';
        String prefix = amt < 0 ? '-$' : '$';
        return prefix + Math.abs(amt).setScale(2).toPlainString()
                                     .replaceAll('(\\d)(?=(\\d{3})+\\.)', '$1,');
    }

    private static String escHtml(String s) {
        if (s == null) return '';
        return s.replace('&','&amp;').replace('<','&lt;').replace('>','&gt;')
                .replace('"','&quot;').replace('\'','&#39;');
    }
}