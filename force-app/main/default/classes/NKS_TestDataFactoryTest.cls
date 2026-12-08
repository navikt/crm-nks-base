@isTest
public class NKS_TestDataFactoryTest {
    @isTest
    static void testCreatePersons() {
        Integer beforePersons = [SELECT Id FROM Person__c].size();

        Test.StartTest();
        NKS_TestDataFactory.createPersons(1);
        Test.StopTest();

        Integer afterPersons = [SELECT Id FROM Person__c].size();

        System.assertEquals(1, afterPersons - beforePersons, 'New person should have been created');
    }

    @isTest
    static void testCreateQuickTexts() {
        Integer beforeQuickTexts = [SELECT Id FROM QuickText].size();

        Test.StartTest();
        NKS_TestDataFactory.createQuickTexts(1);
        Test.StopTest();

        Integer afterQuickTexts = [SELECT Id FROM QuickText].size();

        System.assertEquals(1, afterQuickTexts - beforeQuickTexts, 'New quicktext should have been created');
    }

    @isTest
    static void testCreateLiveChatVisitor() {
        Integer before = [SELECT Id FROM LiveChatVisitor].size();

        Test.StartTest();
        NKS_TestDataFactory.createLiveChatVisitor();
        Test.StopTest();

        Integer after = [SELECT Id FROM LiveChatVisitor].size();

        System.assertEquals(1, after - before, 'New LiveChatVisitor should have been created');
    }

    @isTest
    static void testCreateMessagingSessionsReusesExistingRecords() {
        Account account = new Account(Name = 'Messaging Test Account');
        insert account;
        NKS_TestDataFactory.createMessagingSessions(0, account.Id);
        MessagingEndUser existingEndUser = [
            SELECT Id, MessagingChannelId
            FROM MessagingEndUser
            WHERE AccountId = :account.Id
            LIMIT 1
        ];

        Test.startTest();
        List<MessagingSession> sessions = NKS_TestDataFactory.createMessagingSessions(1, account.Id);
        Test.stopTest();

        System.assertEquals(1, sessions.size(), 'The requested number of sessions should be created');
        for (MessagingSession session : sessions) {
            System.assertEquals(
                existingEndUser.MessagingChannelId,
                session.MessagingChannelId,
                'Channel should be reused'
            );
            System.assertEquals(existingEndUser.Id, session.MessagingEndUserId, 'End user should be reused');
        }
    }

    @isTest
    static void testCreateMessagingSessionsReusesExistingChannel() {
        Account account = new Account(Name = 'Messaging Test Account');
        insert account;
        List<MessagingChannel> channels = [
            SELECT Id
            FROM MessagingChannel
            WHERE DeveloperName = 'TestChannel'
            LIMIT 1
        ];
        MessagingChannel channel;
        if (channels.isEmpty()) {
            channel = new MessagingChannel(
                MasterLabel = 'TestChannel',
                DeveloperName = 'TestChannel',
                IsActive = true,
                MessageType = 'Text',
                MessagingPlatformKey = 'TestChannel'
            );
            System.runAs(new User(Id = UserInfo.getUserId())) {
                insert channel;
            }
        } else {
            channel = channels[0];
        }

        Test.startTest();
        MessagingSession session = NKS_TestDataFactory.createMessagingSessions(1, account.Id)[0];
        Test.stopTest();

        System.assertEquals(channel.Id, session.MessagingChannelId, 'Existing channel should be reused');
        MessagingEndUser endUser = [SELECT AccountId FROM MessagingEndUser WHERE Id = :session.MessagingEndUserId];
        System.assertEquals(account.Id, endUser.AccountId, 'New end user should belong to the requested account');
    }

    @isTest
    static void testCreateMessagingSessionsForDifferentAccounts() {
        List<Account> accounts = new List<Account>{
            new Account(Name = 'First Messaging Test Account'),
            new Account(Name = 'Second Messaging Test Account')
        };
        insert accounts;
        MessagingSession firstSession = NKS_TestDataFactory.createMessagingSessions(1, accounts[0].Id)[0];

        Test.startTest();
        MessagingSession secondSession = NKS_TestDataFactory.createMessagingSessions(1, accounts[1].Id)[0];
        Test.stopTest();

        System.assertEquals(
            firstSession.MessagingChannelId,
            secondSession.MessagingChannelId,
            'Channel should be reused'
        );
        System.assertNotEquals(
            firstSession.MessagingEndUserId,
            secondSession.MessagingEndUserId,
            'Accounts need separate end users'
        );
        MessagingEndUser endUser = [
            SELECT AccountId
            FROM MessagingEndUser
            WHERE Id = :secondSession.MessagingEndUserId
        ];
        System.assertEquals(accounts[1].Id, endUser.AccountId, 'End user should belong to the requested account');
    }

    @isTest
    static void testCreateNavUnits() {
        Integer before = [SELECT Id FROM NavUnit__c].size();

        Test.StartTest();
        NKS_TestDataFactory.createNavUnits(5);
        Test.StopTest();

        Integer after = [SELECT Id FROM NavUnit__c].size();

        System.assertEquals(5, after - before, 'New NavUnit__c should have been created');
    }
}
