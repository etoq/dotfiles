-- Route new main windows once. Manual moves and dialogs retain their own tags.
local gears = require('gears')
local desks = {
 ['linux-re-atlas']=1,
 kitty=2, ['lazyssh-terminal']=2, neovim=2, nvim=2, neovide=2,
 ['ghidra-ghidra']=3, ida=3, ida64=3, ['ida-pro']=3,
 ['codex-terminal']=4, codex=4, ['openai-codex']=4, chatgpt=4,
 ['md.obsidian.obsidian']=4, obsidian=4,
 zen=5, ['zen-browser']=5,
 ['virt-manager']=6, ['virt-viewer']=6, ['remote-viewer']=6,
 yandexmusic=7, discord=7, ayugram=7, ['org.telegram.desktop']=7,
 ['com.ayugram.desktop']=7, telegramdesktop=7,
}
local function route(c, follow)
 if not c.valid or c.type~='normal' or c.transient_for or c.sticky or c.skip_taskbar then return end
 local id=desks[(c.class or ''):lower()]
 local t=id and c.screen.tags[id]
 if not t or c.first_tag==t or #c:tags()>1 then return end
 c:move_to_tag(t)
 if follow and not c.minimized and not t.selected then t:view_only() end
end
local function manage(c)
 if awesome.startup then return end
 gears.timer.delayed_call(function() route(c,client.focus==c) end)
end
if tiffany.manage_desk then client.disconnect_signal('manage',tiffany.manage_desk) end
tiffany.manage_desk=manage
tiffany.desks=desks
tiffany.route=route
client.connect_signal('manage',manage)
