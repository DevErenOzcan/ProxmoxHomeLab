-- A logged-in user may show only the address they send from in From: and
-- Sender:. Postfix already ties that envelope address to the login
-- (smtpd_sender_login_maps); this ties the headers the reader sees to it.
local rspamd_util = require "rspamd_util"

local function lower_addr(a)
  return a and a.addr and a.addr:lower() or nil
end

rspamd_config:register_symbol({
  name = 'HOMELAB_FORGED_HEADER_FROM',
  type = 'prefilter',
  priority = 10,
  callback = function(task)
    if not task:get_user() then return false end
    local env = task:get_from('smtp')
    local env_addr = env and lower_addr(env[1])
    local shown = {}
    for _, a in ipairs(task:get_from('mime') or {}) do table.insert(shown, a) end
    local sender = task:get_header('Sender')
    if sender then
      for _, a in ipairs(rspamd_util.parse_mail_address(sender, task:get_mempool()) or {}) do
        table.insert(shown, a)
      end
    end
    for _, a in ipairs(shown) do
      local addr = lower_addr(a)
      if not env_addr or addr ~= env_addr then
        task:set_pre_result('reject', 'From/Sender (' .. tostring(addr) .. ') is not the account\'s address', 'homelab')
        return true
      end
    end
    return false
  end,
})
