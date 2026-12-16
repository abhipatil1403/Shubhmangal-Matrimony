package com.shubhmangalmatrimony.app.feature.member

import kotlinx.coroutines.flow.Flow
import java.io.IOException
import java.util.UUID

internal fun interface MemberChatSignals {
    fun events(account: UUID, accessToken: String): Flow<Unit>
}

internal class ChatSignalTransportFailure : IOException()
