// Run with node --test scripts/scan-mail.test.js. No Apple events or network requests.
const { test } = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const vm = require('node:vm')
const { handle } = vm.runInNewContext(
    fs.readFileSync(`${__dirname}/../App/ScanMail.js`, 'utf8') + '\n;({handle})'
)

function fixture() {
    const account = { id: () => 'test', mailboxes: () => [] }
    const inbox = { account: () => account, name: () => 'Inbox' }
    const junk = { account: () => account, name: () => 'Junk' }
    const moved = []
    let reads = 0
    const msg = {
        id: () => 42, messageId: () => '42@example.org', sender: () => 'news@example.org',
        subject: () => 'Weekly', mailbox: () => inbox, dateReceived: () => new Date(1234000),
        allHeaders: () => 'List-ID: <news.example.org>', content: () => { reads++; return 'Private' },
        readStatus: () => false, flaggedStatus: () => msg.flagIndex >= 0
    }
    inbox.messages = { byId: () => msg }
    const mail = {
        inbox, accounts: { byId: () => account }, junkMailbox: { mailboxes: () => [junk] },
        move: (message, { to }) => moved.push([message, to])
    }
    const ask = (op, options = {}) => handle(mail, { op, id: 42, folder: {}, ...options })
    return { ask, mail, msg, junk, moved, bodyReads: () => reads }
}

test('headers-only preview never fetches content or changes Mail', () => {
    const { ask, msg, moved, bodyReads } = fixture()
    const result = ask('read', { limit: 0 })
    assert.match(result.headers, /List-ID/)
    assert.equal(result.body, '')
    assert.equal(bodyReads(), 0)
    assert.equal(msg.flaggedStatus(), false)
    assert.equal(moved.length, 0)
})

test('rejects changed messages and ambiguous Junk folders', () => {
    const { ask, mail, junk, moved } = fixture()
    const { identity } = ask('read')
    for (const key of Object.keys(identity)) {
        assert.throws(() => ask('junk', { expected: { ...identity, [key]: 'changed' } }))
    }
    mail.junkMailbox.mailboxes = () => [junk, junk]
    assert.throws(() => ask('junk', { expected: identity }))
    assert.equal(moved.length, 0)
})

test('moves to the same account only, and never overwrites flags', () => {
    const { ask, msg, junk, moved, mail } = fixture()
    const { identity: expected } = ask('read')
    mail.junkMailbox.mailboxes = () => [{ account: () => ({ id: () => 'other' }) }, junk]
    ask('flag', { expected })
    assert.equal(msg.flagIndex, 1)
    assert.throws(() => ask('flag', { expected }))
    ask('junk', { expected })
    assert.deepEqual(moved, [[msg, junk]])
})
test('an automatic retry leaves mail the person has opened', () => {
    const { ask, msg, moved } = fixture()
    const { identity: expected, read } = ask('read')
    assert.equal(read, false)
    msg.readStatus = () => true
    assert.equal(ask('read').read, true)
    assert.throws(() => ask('junk', { expected, unread: true }))
    assert.equal(moved.length, 0)
    ask('junk', { expected })
    assert.equal(moved.length, 1)
})
