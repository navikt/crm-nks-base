public with sharing class NKS_CallAuthenticationController {
    @AuraEnabled
    public static Boolean getCallAuthenticationStatus(Id caseId) {
        if (caseId == null) {
            throw new AuraHandledException('A call case ID is required.');
        }

        List<Case> cases = [
            SELECT AccountId, Account.CRM_Person__r.Name, Origin, NKS_Puzzel_Session_Id__c
            FROM Case
            WHERE Id = :caseId
            WITH USER_MODE
        ];
        if (cases.isEmpty()) {
            throw new AuraHandledException('The call case is not accessible.');
        }
        Case callCase = cases[0];
        if (
            callCase.Origin != 'Phone' ||
            callCase.AccountId == null ||
            String.isBlank(callCase.NKS_Puzzel_Session_Id__c)
        ) {
            return false;
        }

        if (NKS_PuzzelCallData.getEnquiryLogObject() == null && !Test.isRunningTest()) {
            logError('Puzzel EnquiryLog is not available', caseId);
            throw new AuraHandledException('Puzzel EnquiryLog is not available.');
        }

        List<Map<String, Object>> matchingLogs = new List<Map<String, Object>>();
        for (
            Object enquiryLog : NKS_PuzzelCallData.getEnquiryLogs(new List<String>{ callCase.NKS_Puzzel_Session_Id__c })
        ) {
            Map<String, Object> log = (Map<String, Object>) enquiryLog;
            if ((String) log.get('puzzel__SessionId__c') == callCase.NKS_Puzzel_Session_Id__c) {
                matchingLogs.add(log);
            }
        }
        if (!matchingLogs.isEmpty()) {
            String personFnr = callCase.Account.CRM_Person__r == null ? null : callCase.Account.CRM_Person__r.Name;
            Boolean isAuthenticated =
                NKS_PuzzelCallData.getAuthenticationStatus((String) matchingLogs[0].get('puzzel__CaseId__c')) == 'true';
            Boolean hasConflictingAuthentication = false;
            Boolean hasPuzzelError = false;
            for (Map<String, Object> log : matchingLogs) {
                String puzzelCaseId = (String) log.get('puzzel__CaseId__c');
                if (String.isBlank(personFnr) || NKS_PuzzelCallData.normalizeLookupValue(puzzelCaseId) != personFnr) {
                    logError('EnquiryLog person does not match the linked person', caseId);
                    return false;
                }
                String authenticationStatus = NKS_PuzzelCallData.getAuthenticationStatus(puzzelCaseId);
                Boolean logIsAuthenticated = authenticationStatus == 'true';
                hasPuzzelError = hasPuzzelError || authenticationStatus == 'error';
                hasConflictingAuthentication = hasConflictingAuthentication || logIsAuthenticated != isAuthenticated;
            }
            if (hasPuzzelError) {
                logError('Puzzel reported an authentication error', caseId);
                return false;
            }
            if (hasConflictingAuthentication) {
                logError('Conflicting EnquiryLog authentication statuses found', caseId);
                return false;
            }
            return isAuthenticated;
        }
        return false;
    }

    private static void logError(String message, Id caseId) {
        LoggerUtility logger = new LoggerUtility('CallFlowController');
        logger.error(message + ' for call case ' + caseId, null, CRM_ApplicationDomain.Domain.NKS);
        logger.publish();
    }
}
