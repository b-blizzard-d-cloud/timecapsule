<?php
// Events for background work (LR7). The web server only PUBLISHES events; the Lambda functions
// timecapsule-dev-mailer and timecapsule-dev-opener do the rest. See docs/events.md.
//
// Topic: EVENTS_TOPIC_ARN (timecapsule-dev-events). Credentials come from the EC2 instance role
// (timecapsule-dev-app-role, policy timecapsule-dev-app-events: sns:Publish on this topic only).

// The SNS client is created once per request.
function sns_client(): Aws\Sns\SnsClient
{
    static $client = null;
    if ($client === null) {
        $client = new Aws\Sns\SnsClient([
            'version' => 'latest',
            'region' => config('AWS_REGION', 'eu-central-1'),
        ]);
    }
    return $client;
}

// Publishes "capsule.sealed". The event carries ids and the open time only: no title, no message
// text, no e-mail address. The mailer reads what it needs from the database.
function events_publish_capsule_sealed(array $capsule): void
{
    $topic = config('EVENTS_TOPIC_ARN');
    if ($topic === null) {
        throw new RuntimeException('EVENTS_TOPIC_ARN is not set in .env');
    }

    $event = [
        'type' => 'capsule.sealed',
        'version' => 1,
        'eventId' => events_uuid(),
        'occurredAt' => gmdate('Y-m-d\TH:i:s\Z'),
        'capsule' => [
            'id' => (int) $capsule['id'],
            'openAt' => str_replace(' ', 'T', (string) $capsule['open_at']) . 'Z', // stored as UTC
        ],
        'recipient' => [
            'userId' => (int) $capsule['user_id'],
        ],
    ];

    try {
        sns_client()->publish([
            'TopicArn' => $topic,
            'Message' => json_encode($event, JSON_UNESCAPED_SLASHES | JSON_THROW_ON_ERROR),
        ]);
    } catch (Throwable $e) {
        // The capsule row is already saved; the user is told that the notification step failed.
        error_log('events: capsule.sealed not published: ' . get_class($e) . ': ' . $e->getMessage());
        abort(502, 'The notification service is temporarily unavailable. Your capsule is saved.');
    }
}

// Random UUID version 4, used as eventId (the mailer uses it to skip duplicate deliveries).
function events_uuid(): string
{
    $b = random_bytes(16);
    $b[6] = chr((ord($b[6]) & 0x0f) | 0x40);
    $b[8] = chr((ord($b[8]) & 0x3f) | 0x80);
    return vsprintf('%s%s-%s-%s-%s-%s%s%s', str_split(bin2hex($b), 4));
}
