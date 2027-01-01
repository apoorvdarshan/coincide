// Static JXA program, invoked by MailReader. Input and output are JSON, never script source.
function run() {
    ObjC.import('Foundation')
    const data = $.NSFileHandle.fileHandleWithStandardInput.readDataToEndOfFile
    const request = JSON.parse(ObjC.unwrap($.NSString.alloc.initWithDataEncoding(data, $.NSUTF8StringEncoding)))
    const mail = Application('com.apple.mail')
    if (!mail.running()) throw Error('Open Mail first.')
    return JSON.stringify(handle(mail, request))
}

function folders(account, parent, path, result) {
    const children = parent.mailboxes()
    for (let i = 0; i < children.length; i++) {
        const child = children[i]
        const names = path.concat([child.name()])
        result.push({account: account.id(), label: account.name(), path: names})
        folders(account, child, names, result)
    }
}

function locate(mail, folder) {
    if (!folder.account) return mail.inbox
    let item = mail.accounts.byId(folder.account)
    for (let i = 0; i < folder.path.length; i++) item = item.mailboxes.byName(folder.path[i])
    return item
}

function junkFor(mail, accountID) {
    // Never guess a destination in another account.
    const children = mail.junkMailbox.mailboxes() || []
    const matches = children.filter(box => box.account().id() === accountID)
    if (matches.length === 1) return matches[0]
    const account = mail.accounts.byId(accountID)
    let choices = []
    account.mailboxes().forEach(box => {
        if (/^(junk|junk e-mail|junk email|spam)$/i.test(box.name())) choices.push(box)
        if (/^\[(gmail|google mail)\]$/i.test(box.name())) {
            choices = choices.concat(box.mailboxes().filter(sub => /^spam$/i.test(sub.name())))
        }
    })
    if (choices.length !== 1 || choices[0].account().id() !== accountID) throw Error('No unique Junk folder.')
    return choices[0]
}

function handle(mail, request) {
    if (request.op === 'folders') {
        const result = []
        mail.accounts().forEach(account => folders(account, account, [], result))
        return result
    }
    const box = locate(mail, request.folder)
    if (request.op === 'index') {
        const tests = []
        if (request.start != null) tests.push({dateReceived: {_greaterThan: new Date(request.start - 1000)}})
        if (request.end != null) tests.push({dateReceived: {_lessThan: new Date(request.end)}})
        if (request.unread) tests.push({readStatus: false})
        if (request.sender) tests.push({sender: {_contains: request.sender}})
        const messages = tests.length ? box.messages.whose(tests.length === 1 ? tests[0] : {_and: tests}) : box.messages
        return messages.id() || []
    }

    const msg = box.messages.byId(request.id)
    const current = msg.mailbox()
    if (request.folder.account && current.name() !== request.folder.path[request.folder.path.length - 1])
        throw Error('Message left original folder.')
    const identity = {
        id: msg.id(), messageID: msg.messageId() || '', sender: msg.sender() || '',
        subject: msg.subject() || '', received: msg.dateReceived().getTime(),
        account: current.account().id(), folderName: current.name()
    }
    if (identity.id !== request.id || (request.folder.account && identity.account !== request.folder.account))
        throw Error('Different message or account.')
    if (request.op === 'read') {
        if (request.unread && msg.readStatus()) throw Error('Already read.')
        const headers = msg.allHeaders()
        if (!headers) throw Error('Headers unavailable.')
        const body = request.limit ? String(msg.content() || '').slice(0, request.limit * 2) : ''
        return {identity, headers, body, read: msg.readStatus()}
    }
    if (!identity.messageID || !Object.keys(identity).every(k => identity[k] === request.expected[k]))
        throw Error('Message changed.')
    if (request.unread && msg.readStatus()) throw Error('Already read.')
    if (request.op === 'flag') {
        if (msg.flaggedStatus()) throw Error('Already flagged.')
        msg.flagIndex = 1
        if (!msg.flaggedStatus()) throw Error('Flag not confirmed.')
    } else if (request.op === 'junk') {
        const target = junkFor(mail, identity.account)
        if (identity.folderName === target.name()) throw Error('Already in Junk.')
        mail.move(msg, {to: target})
    } else throw Error('Unknown operation.')
    return true
}
