import { createElement } from 'lwc';
import { setImmediate } from 'timers';
import { getRecord } from 'lightning/uiRecordApi';
import { isEmpEnabled, subscribe, unsubscribe } from 'lightning/empApi';
import LoggerUtility from 'c/loggerUtility';
import getCallAuthenticationStatus from '@salesforce/apex/NKS_CallAuthenticationController.getCallAuthenticationStatus';
import NksCallAuthenticationBadge from 'c/nksCallAuthenticationBadge';

jest.mock(
    '@salesforce/apex/NKS_CallAuthenticationController.getCallAuthenticationStatus',
    () => ({ default: jest.fn() }),
    { virtual: true }
);

jest.mock('c/loggerUtility', () => ({ __esModule: true, default: { logError: jest.fn() } }), { virtual: true });

const CASE_ID = '500000000000001AAA';
const SESSION_ID = 'TEST_SESSION';
const flushPromises = () => new Promise(setImmediate);

async function mountBadge(result) {
    getCallAuthenticationStatus.mockResolvedValue(result);
    const element = createElement('c-nks-call-authentication-badge', {
        is: NksCallAuthenticationBadge
    });
    element.recordId = CASE_ID;
    document.body.appendChild(element);
    getRecord.emit({
        id: CASE_ID,
        fields: {
            AccountId: { value: '001000000000001AAA' },
            Origin: { value: 'Phone' },
            NKS_Puzzel_Session_Id__c: { value: SESSION_ID }
        }
    });
    await flushPromises();
    return element;
}

describe('c-nks-call-authentication-badge authentication status', () => {
    beforeEach(() => {
        isEmpEnabled.mockResolvedValue(true);
        subscribe.mockResolvedValue({ channel: '/event/NKS_Call_Authentication_Changed__e' });
        unsubscribe.mockResolvedValue({ successful: true });
        jest.spyOn(console, 'error').mockImplementation(() => {});
    });

    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
        jest.restoreAllMocks();
    });

    it.each([
        [true, 'Bekreftet identitet'],
        [false, 'Ikke bekreftet identitet']
    ])('keeps the badge hidden until Apex returns %s', async (isAuthenticated, label) => {
        let resolveLookup;
        const pendingLookup = new Promise((resolve) => {
            resolveLookup = resolve;
        });
        const element = await mountBadge(pendingLookup);

        expect(getCallAuthenticationStatus).toHaveBeenCalledWith({ caseId: CASE_ID });
        expect(element.shadowRoot.querySelector('lightning-badge')).toBeNull();
        expect(LoggerUtility.logError).not.toHaveBeenCalled();

        resolveLookup(isAuthenticated);
        await flushPromises();

        expect(element.shadowRoot.querySelector('lightning-badge').label).toBe(label);
    });

    it('shows yellow on a streaming error before Apex returns', async () => {
        let resolveLookup;
        const pendingLookup = new Promise((resolve) => {
            resolveLookup = resolve;
        });
        subscribe.mockRejectedValue(new Error('Subscription failed'));
        const element = await mountBadge(pendingLookup);

        expect(element.shadowRoot.querySelector('lightning-badge').label).toBe('Ikke bekreftet identitet');
        expect(LoggerUtility.logError).toHaveBeenCalled();

        resolveLookup(true);
        await flushPromises();

        expect(element.shadowRoot.querySelector('lightning-badge').label).toBe('Ikke bekreftet identitet');
    });

    it.each([
        [true, 'Bekreftet identitet'],
        [false, 'Ikke bekreftet identitet']
    ])('derives the badge from authentication=%s', async (isAuthenticated, label) => {
        const element = await mountBadge(isAuthenticated);

        const badge = element.shadowRoot.querySelector('lightning-badge');
        expect(badge.label).toBe(label);
        expect(badge.classList.contains('slds-theme_success')).toBe(isAuthenticated);
        expect(badge.classList.contains('custom-badge')).toBe(!isAuthenticated);
        expect(element.shadowRoot.querySelector('[role="alert"]')).toBeNull();
        expect(LoggerUtility.logError).not.toHaveBeenCalled();
    });

    it.each([
        [true, 'Bekreftet identitet'],
        [false, 'Ikke bekreftet identitet']
    ])('updates the yellow badge after authentication changes to %s', async (isAuthenticated, label) => {
        const element = await mountBadge(false);
        getCallAuthenticationStatus.mockResolvedValue(isAuthenticated);

        const eventCallback = subscribe.mock.calls[0][2];
        eventCallback({ data: { payload: { SessionId__c: SESSION_ID } } });
        await flushPromises();

        expect(element.shadowRoot.querySelector('[role="alert"]')).toBeNull();
        expect(element.shadowRoot.querySelector('lightning-badge').label).toBe(label);
    });

    it('shows yellow and logs a failed lookup, then recovers after a successful update', async () => {
        const element = await mountBadge(true);
        const error = { body: { message: 'Lookup failed' } };
        getCallAuthenticationStatus.mockRejectedValue(error);
        const eventCallback = subscribe.mock.calls[0][2];

        eventCallback({ data: { payload: { SessionId__c: SESSION_ID } } });
        await flushPromises();

        expect(element.shadowRoot.querySelector('lightning-badge').label).toBe('Ikke bekreftet identitet');
        expect(LoggerUtility.logError).toHaveBeenCalledWith(
            'NKS',
            'CallAuthentication',
            error,
            'Unable to retrieve call authentication status.',
            CASE_ID
        );

        getCallAuthenticationStatus.mockResolvedValue(true);
        eventCallback({ data: { payload: { SessionId__c: SESSION_ID } } });
        await flushPromises();

        expect(element.shadowRoot.querySelector('lightning-badge').label).toBe('Bekreftet identitet');
    });

    it('shows yellow and logs a case-loading error', async () => {
        const element = await mountBadge(true);

        getRecord.error({ message: 'Case loading failed' });
        await flushPromises();

        expect(element.shadowRoot.querySelector('lightning-badge').label).toBe('Ikke bekreftet identitet');
        expect(LoggerUtility.logError).toHaveBeenCalledWith(
            'NKS',
            'CallAuthentication',
            expect.anything(),
            'Unable to retrieve the call case.',
            CASE_ID
        );
    });

    it('shows yellow and logs a streaming error even when the lookup authenticates', async () => {
        const error = new Error('Subscription failed');
        subscribe.mockRejectedValue(error);
        const element = await mountBadge(true);

        expect(element.shadowRoot.querySelector('lightning-badge').label).toBe('Ikke bekreftet identitet');
        expect(LoggerUtility.logError).toHaveBeenCalledWith(
            'NKS',
            'CallAuthentication',
            error,
            'Unable to receive call authentication changes.',
            CASE_ID
        );
    });

    it('clears the banner when navigating to another case', async () => {
        const element = await mountBadge(false);

        element.recordId = '500000000000002AAA';
        await flushPromises();

        expect(element.shadowRoot.querySelector('[role="alert"]')).toBeNull();
        expect(element.shadowRoot.querySelector('lightning-badge')).toBeNull();
    });

    it('hides the badge when the case is no longer eligible for authentication', async () => {
        const element = await mountBadge(true);

        getRecord.emit({
            id: CASE_ID,
            fields: {
                AccountId: { value: '001000000000001AAA' },
                Origin: { value: 'Web' },
                NKS_Puzzel_Session_Id__c: { value: SESSION_ID }
            }
        });
        await flushPromises();

        expect(element.shadowRoot.querySelector('lightning-badge')).toBeNull();
    });
});
