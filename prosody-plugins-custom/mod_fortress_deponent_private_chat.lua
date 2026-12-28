-- mod_fortress_deponent_private_chat
--
-- Refuses private chat messages addressed to the deponent.
--
-- The web client already keeps the deponent out of every private-message menu and
-- drops such a send in its chat middleware (react/features/chat/middleware.ts), but
-- those checks run in the sender's browser. A modified client can call
-- lib-jitsi-meet's sendPrivateTextMessage() directly, and before this module Prosody
-- delivered that message. This is the server-side block.
--
-- The recipient's role comes from their own presence (<jitsi_participant_fortressRole>,
-- set client-side via conference.setLocalParticipantProperty('fortressRole', ...); see
-- mod_filter_iq_jibri.lua). It is the deponent's own client that declares it, so a
-- sender cannot clear it to get a message through.
--
-- Only stanzas with a <body> are refused, which is chat text. Body-less private
-- stanzas (json-message endpoint messages, chat states) still pass, so features that
-- signal one participant directly keep working for the deponent.
--
-- The sender gets a <not-allowed/> error, which lib-jitsi-meet reports as a chat error.
--
-- Enable via docker-jitsi-meet/.env (MUC component, alongside the other MUC modules):
--   XMPP_MUC_MODULES=fortress_room_ended,fortress_deponent_private_chat
-- with this file copied into ${CONFIG}/prosody/prosody-plugins-custom/. Prosody reads
-- the module list at start, so recreate the prosody container after changing it.
local st = require 'util.stanza';

local FORTRESS_ROLE_PRESENCE_ELEMENT = 'jitsi_participant_fortressRole';
local DEPONENT_ROLE = 'deponent';
local ERROR_TEXT = 'Private messages to the deponent are not allowed.';

local function is_deponent(occupant)
    local presence = occupant and occupant:get_presence();

    return presence ~= nil and presence:get_child_text(FORTRESS_ROLE_PRESENCE_ELEMENT) == DEPONENT_ROLE;
end

module:hook('muc-private-message', function(event)
    local room, stanza, origin = event.room, event.stanza, event.origin;

    if not stanza:get_child('body') then
        return;
    end

    local recipient = room:get_occupant_by_nick(stanza.attr.to);

    if not is_deponent(recipient) then
        return;
    end

    module:log('info', 'Refused a private message to the deponent in %s from %s', room.jid, stanza.attr.from);

    if origin and origin.send and origin.full_jid then
        local reply = st.error_reply(stanza, 'cancel', 'not-allowed', ERROR_TEXT);

        -- stanza.attr.from is the sender's room nick at this point; answer the session.
        reply.attr.from = stanza.attr.to;
        reply.attr.to = origin.full_jid;
        origin.send(reply);
    end

    -- false stops muc.lib.lua's handle_message_to_occupant from routing the message.
    return false;
end, 10);

module:log('info', 'Loaded: private messages to the deponent are refused on %s', module.host);
