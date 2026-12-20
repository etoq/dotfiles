import Gtk from 'gi://Gtk?version=3.0';
import Gdk from 'gi://Gdk?version=3.0';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import Pango from 'gi://Pango';
const H=GLib.get_home_dir();
const display=(GLib.getenv('DISPLAY')||'default').replace(/[^a-zA-Z0-9]/g,'_');
const app=new Gtk.Application({application_id:`local.tiffany.Deck.d${display}`});
let win;
function label(text,cls=''){const w=new Gtk.Label({label:text,xalign:0});if(cls)w.get_style_context().add_class(cls);return w;}
function box(vertical,spacing=0){return new Gtk.Box({orientation:vertical?Gtk.Orientation.VERTICAL:Gtk.Orientation.HORIZONTAL,spacing});}
function icon(name,size=16){
 const image=new Gtk.Image({icon_name:name+'-symbolic',pixel_size:size,valign:Gtk.Align.CENTER});
 image.set_size_request(size,size);
 return image;
}
function caption(symbol,text,style='tool-title'){
 const row=box(false,9);
 row.set_valign(Gtk.Align.CENTER);
 row.pack_start(icon(symbol),false,false,0);
 row.pack_start(label(text,style),false,false,0);
 row.get_style_context().add_class(style==='status-label'?'status-caption':'caption');
 return row;
}
function iconButton(symbol,text,tip=''){
 const button=new Gtk.Button(), content=box(false,8);
 const image=icon(symbol),title=label(text);
 content.set_halign(Gtk.Align.CENTER);
 content.pack_start(image,false,false,0);
 if(text)content.pack_start(title,false,false,0);
 button.add(content);
 if(tip)button.set_tooltip_text(tip);
 button.update=(name,value)=>{
  image.set_property('icon-name',name+'-symbolic');
  title.set_text(value);
 };
 return button;
}
function clipped(text,style){
 const w=label(text,style);
 w.set_ellipsize(Pango.EllipsizeMode.END);
 w.set_hexpand(true);
 w.set_max_width_chars(44);
 return w;
}
function launch(argv){Gio.Subprocess.new(argv,Gio.SubprocessFlags.NONE);app.quit();}
function action(name){launch([`${H}/.local/bin/panel-action`,name]);}
app.connect('activate',()=>{
 if(win){app.quit();return;}
 const css=new Gtk.CssProvider();css.load_from_path(`${H}/.config/panel-lab/dashboard.css`);
 Gtk.StyleContext.add_provider_for_screen(Gdk.Screen.get_default(),css,Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);
 win=new Gtk.ApplicationWindow({application:app,title:'Tiffany Control Deck',decorated:false,resizable:false,type_hint:Gdk.WindowTypeHint.DIALOG});
 const monitor=Gdk.Display.get_default().get_primary_monitor()||Gdk.Display.get_default().get_monitor(0);
 const deckHeight=Math.min(420,monitor.get_workarea().height-60);
 const healthHeight=Math.min(970,monitor.get_workarea().height-60);win.set_default_size(660,deckHeight);
 win.set_wmclass('panel-dashboard','panel-dashboard');win.set_keep_above(true);win.set_skip_taskbar_hint(true);
 win.set_position(Gtk.WindowPosition.CENTER);win.get_style_context().add_class('deck');
 let lastSize='';win.connect('size-allocate',(_,size)=>{const key=`${size.width}:${size.height}`;if(key===lastSize)return;lastSize=key;
  const area=monitor.get_workarea();win.move(area.x+Math.max(0,Math.floor((area.width-size.width)/2)),area.y+Math.max(0,Math.floor((area.height-size.height)/2)));
 });
 win.connect('key-press-event',(_,e)=>{if(e.get_keyval()[1]===Gdk.KEY_Escape){app.quit();return true;}return false;});
 const root=box(true,12);root.set_border_width(18);win.add(root);
 const header=box(false,9);
 header.pack_start(caption('view-grid','ZER0 / CONTROL DECK','hero'),true,true,0);
 const close=iconButton('window-close','','Закрыть · Esc');
 close.get_accessible().set_name('Закрыть');
 close.connect('clicked',()=>app.quit());
 header.pack_end(close,false,false,0);root.pack_start(header,false,false,0);
 const pages=new Gtk.Stack({transition_type:Gtk.StackTransitionType.CROSSFADE,transition_duration:120,homogeneous:false});root.pack_start(pages,true,true,0);
 const main=box(true,12);pages.add_named(main,'main');
 const healthButton=iconButton('preferences-system','Состояние');header.pack_end(healthButton,false,false,0);
 const health=box(true,12);pages.add_named(health,'health');
 health.pack_start(label('ОБСЛУЖИВАНИЕ','section'),false,false,0);
 const healthScroll=new Gtk.ScrolledWindow({hscrollbar_policy:Gtk.PolicyType.NEVER,vscrollbar_policy:Gtk.PolicyType.AUTOMATIC});
 const healthRows=box(true,8);healthScroll.add(healthRows);health.pack_start(healthScroll,true,true,0);
 const healthActions=box(false,8);const refreshHealth=new Gtk.Button({label:'Обновить'});const refreshQuota=new Gtk.Button({label:'Проверить место Proton'});
 healthActions.pack_start(refreshHealth,false,false,0);healthActions.pack_start(refreshQuota,false,false,0);health.pack_end(healthActions,false,false,0);
 const healthFeedback=label('','description');healthFeedback.set_line_wrap(true);healthFeedback.set_max_width_chars(58);health.pack_end(healthFeedback,false,false,0);
 const unlockKeys=new Gtk.Button({label:'Разблокировать ключи'});health.pack_end(unlockKeys,false,false,0);
 function loadHealth(done=()=>{}){request([`${H}/.local/bin/workstation-status`],out=>{
  try{const data=JSON.parse(out);unlockKeys.set_visible(Boolean(data.needs_unlock));for(const child of healthRows.get_children())child.destroy();
   for(const [title,value] of data.rows){const item=box(true,4);item.get_style_context().add_class('controls');item.pack_start(label(title,'section'),false,false,0);
    const text=label(value,'tool-title');text.set_line_wrap(true);text.set_max_width_chars(58);text.set_selectable(true);item.pack_start(text,false,false,0);healthRows.pack_start(item,false,false,0);}
   healthRows.show_all();
  }catch(e){console.error(String(e));healthFeedback.set_text('Не удалось прочитать данные состояния.');}
  done();
 },err=>{healthFeedback.set_text(err);done();});}
 healthButton.connect('clicked',()=>{const show=pages.get_visible_child_name()!=='health';pages.set_visible_child_name(show?'health':'main');healthButton.update(show?'go-previous':'preferences-system',show?'Назад':'Состояние');if(show)loadHealth();win.resize(660,show?healthHeight:deckHeight);win.set_position(Gtk.WindowPosition.CENTER);});
 refreshHealth.connect('clicked',()=>{
  refreshHealth.set_sensitive(false);refreshHealth.set_label('Обновление…');healthFeedback.set_text('Получение свежих данных SMART и Btrfs. Может потребоваться пароль администратора.');
  const done=()=>{refreshHealth.set_sensitive(true);refreshHealth.set_label('Обновить');};
  request([`${H}/.local/bin/workstation-status`,'--refresh'],()=>{healthFeedback.set_text(`Обновлено в ${GLib.DateTime.new_now_local().format('%H:%M:%S')}`);loadHealth(done);},err=>{healthFeedback.set_text(`Не обновлено: ${err}`);done();});
 });
 refreshQuota.connect('clicked',()=>request([`${H}/.local/bin/proton-quota`,'--refresh'],()=>loadHealth(),err=>{healthFeedback.set_text(err);loadHealth();}));
 unlockKeys.connect('clicked',()=>request([`${H}/.local/bin/proton-quota`,'--unlock'],()=>request([`${H}/.local/bin/proton-quota`,'--refresh'],()=>loadHealth(),err=>{healthFeedback.set_text(err);loadHealth();}),err=>{healthFeedback.set_text(err);loadHealth();}));
 const controls=box(true,10);controls.get_style_context().add_class('controls');main.pack_start(controls,false,false,0);
 const grid=new Gtk.Grid({column_spacing:14,row_spacing:7});
 controls.pack_start(grid,false,false,0);
 function field(index,symbol,text,widget){
  const title=caption(symbol,text);
  title.set_size_request(114,-1);
  grid.attach(title,0,index,1,1);
  grid.attach(widget,1,index,1,1);
 }
 function request(args,callback=()=>{},onError=()=>{}){
  try{const proc=Gio.Subprocess.new(args,Gio.SubprocessFlags.STDOUT_PIPE|Gio.SubprocessFlags.STDERR_PIPE);
   proc.communicate_utf8_async(null,null,(p,r)=>{try{const [,out,err]=p.communicate_utf8_finish(r);if(p.get_successful())callback(out.trim());else{console.error(err.trim()||'Не удалось применить настройку');onError(err.trim()||'Не удалось выполнить команду');}}catch(e){console.error(String(e));onError(String(e));}});
  }catch(e){console.error(String(e));onError(String(e));}
 }
 function slider(index,symbol,title,command,minimum,query,parse){
  const row=box(false,12);
  field(index,symbol,title,row);
  const scale=Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL,minimum,100,1);
  scale.set_hexpand(true);scale.set_draw_value(false);scale.set_size_request(240,24);
  scale.get_accessible().set_name(title);
  row.pack_start(scale,true,true,0);
  const value=label('—','percent');value.set_xalign(1);value.set_size_request(48,-1);row.pack_start(value,false,false,0);
  let syncing=false,pending=0,edited=0,dragging=false;
  scale.connect('button-press-event',()=>{dragging=true;return false;});scale.connect('button-release-event',()=>{dragging=false;return false;});
  scale.connect('value-changed',()=>{const n=Math.round(scale.get_value());value.set_text(`${n}%`);if(syncing)return;
   edited=GLib.get_monotonic_time();if(pending)GLib.source_remove(pending);
   pending=GLib.timeout_add(GLib.PRIORITY_DEFAULT,120,()=>{pending=0;request([`${H}/.local/bin/panel-action`,command,String(n)]);return GLib.SOURCE_REMOVE;});
  });
  function refresh(){request(query,out=>{const n=parse(out);if(!Number.isFinite(n)||dragging||GLib.get_monotonic_time()-edited<1000000)return;syncing=true;scale.set_value(n);value.set_text(`${Math.round(n)}%`);syncing=false;});}
  refresh();return refresh;
 }
 const refreshVolume=slider(0,'audio-volume-high','Звук','volume-set',0,['pamixer','--get-volume'],Number);
 const refreshBrightness=slider(1,'display-brightness','Яркость','brightness-set',1,['brightnessctl','-m'],s=>Number(s.split(',')[3]?.replace('%','')));
 const devices=box(false,8);devices.set_homogeneous(true);
 const mute=iconButton('audio-volume-muted','Звук вкл/выкл');
 function showMute(muted){
  mute.update(muted?'audio-volume-high':'audio-volume-muted',muted?'Включить звук':'Выключить звук');
 }
 mute.connect('clicked',()=>request([H+'/.local/bin/panel-action','mute'],()=>{
  request(['pamixer','--get-mute'],s=>showMute(s==='true'));
 }));
 devices.pack_start(mute,true,true,0);
 const audioMode=iconButton('audio-x-generic','Пресет','Переключить профиль звука');
 audioMode.get_style_context().add_class('audio-mode');devices.pack_start(audioMode,true,true,0);
 let audioPending=false;
 function refreshAudioMode(toggle=false){
  if(audioPending)return;audioPending=true;
  if(toggle){audioMode.set_sensitive(false);audioMode.update('content-loading','Переключение…');}
  request([`${H}/.local/bin/audio-preset`,toggle?'toggle':'status'],out=>{
   try{const data=JSON.parse(out);audioMode.update(data.mode==='film'?'media-playback-start':'audio-x-generic',data.label);}
   catch(e){console.error(String(e));audioMode.update('dialog-warning','Ошибка пресета');}
   audioPending=false;audioMode.set_sensitive(true);
  },err=>{console.error(err);audioMode.update('dialog-warning','Пресет недоступен');audioPending=false;audioMode.set_sensitive(true);});
 }
 audioMode.connect('clicked',()=>refreshAudioMode(true));refreshAudioMode();
 const audioRefreshId=GLib.timeout_add(GLib.PRIORITY_DEFAULT,3000,()=>{refreshAudioMode();return GLib.SOURCE_CONTINUE;});
 app.connect('shutdown',()=>GLib.source_remove(audioRefreshId));
 grid.attach(devices,1,4,1,1);
 grid.attach(caption('audio-card','Аудио'),0,4,1,1);
 let deviceSync=false,deviceEdited=0,deviceOptions={};
 function deviceSelector(index,symbol,title,command,key,selectedKey){
  const combo=new Gtk.ComboBoxText();combo.set_hexpand(true);combo.set_size_request(300,-1);
  for(const cell of combo.get_cells()){cell.set_property('ellipsize',Pango.EllipsizeMode.END);cell.set_property('max-width-chars',39);}
  combo.connect('changed',()=>{const id=combo.get_active_id();if(deviceSync||!id)return;deviceEdited=GLib.get_monotonic_time();request([`${H}/.local/bin/deck-system`,command,id],()=>refreshSystem());});
  combo.get_accessible().set_name(title);
  field(index,symbol,title,combo);return {combo,key,selectedKey};
 }
 const output=deviceSelector(2,'audio-headphones','Выход','set-sink','sinks','default_sink');
 const input=deviceSelector(3,'audio-input-microphone','Микрофон','set-source','sources','default_source');
 const separator=new Gtk.Separator({orientation:Gtk.Orientation.HORIZONTAL});
 grid.attach(separator,0,5,2,1);
 function statusRow(index,symbol,title,optional=false){
  const key=caption(symbol,title,'status-label');
  const row=box(false,8),value=clipped('—','status-value');
  const end=box(false,5),alert=icon('dialog-warning',14),extra=label('','status-extra');
  end.pack_start(alert,false,false,0);
  end.pack_start(extra,false,false,0);
  row.pack_start(value,true,true,0);row.pack_end(end,false,false,0);
  end.set_no_show_all(true);alert.set_no_show_all(true);
  end.set_visible(false);extra.show();
  grid.attach(key,0,index,1,1);grid.attach(row,1,index,1,1);
  if(optional){
   key.show_all();row.show_all();
   key.set_no_show_all(true);row.set_no_show_all(true);
  }
  return (text,note='',warn=false,tip='')=>{
   key.set_visible(Boolean(text));row.set_visible(Boolean(text));
   value.set_text(text||'');extra.set_text(note);
   const css=end.get_style_context();
   if(warn)css.add_class('warn');else css.remove_class('warn');
   alert.set_visible(warn);end.set_visible(Boolean(note));
   row.set_tooltip_text(tip||[text,note].filter(Boolean).join(' · '));
  };
 }
 const systemLine=statusRow(6,'computer','Система');
 const profileLine=statusRow(7,'battery','Профиль');
 const vmLine=statusRow(8,'video-display','ВМ');
 const backupLine=statusRow(9,'drive-harddisk','Копии');
 const modeLine=statusRow(10,'preferences-system','Режим',true);
 let systemPending=false;
 function refreshSystem(){
  if(systemPending)return;systemPending=true;
  const proc=Gio.Subprocess.new([`${H}/.local/bin/deck-system`,'status'],Gio.SubprocessFlags.STDOUT_PIPE|Gio.SubprocessFlags.STDERR_PIPE);
  proc.communicate_utf8_async(null,null,(p,r)=>{systemPending=false;try{
   const [,out]=p.communicate_utf8_finish(r);if(!p.get_successful())throw new Error('Статус временно недоступен');const data=JSON.parse(out);deviceSync=true;
   for(const item of [output,input]){
    const opts=JSON.stringify(data[item.key]||[]);
    if(deviceOptions[item.key]!==opts){item.combo.remove_all();for(const d of data[item.key]||[])item.combo.append(d.id,d.label);deviceOptions[item.key]=opts;}
    if(GLib.get_monotonic_time()-deviceEdited>1200000)item.combo.set_active_id(data[item.selectedKey]||'');
    item.combo.set_tooltip_text(item.combo.get_active_text()||null);
   }
   deviceSync=false;
   const info=data.system||{};
   if(typeof info.muted==='boolean')showMute(info.muted);
   const consoles=(info.consoles||[]).join(', ');
   systemLine([info.network,info.gpu].filter(Boolean).join('   ·   ')||data.details||'—',
              consoles,Boolean(consoles),consoles?'Открытая локальная консоль · '+consoles:'');
   profileLine(info.profile||'—',info.battery_health?'Ресурс АКБ '+info.battery_health+'%':'',
               false,'Профиль TLP и остаточная ёмкость аккумулятора');
   const names=(data.vms||[]).join(', ');
   vmLine(data.vm_available===false?'Служба недоступна':names||'Все выключены');
   modeLine((info.modes||[]).join('   ·   '));
   const b=data.backup||{};
   const day=s=>s?GLib.DateTime.new_from_iso8601(s,GLib.TimeZone.new_local())?.to_local().format('%d.%m')||'—':'—';
   const failed=b.state==='failed'||b.state==='error'||b.full_failed||b.partial_failed;
   const full='Полная '+day(b.full_date||b.last_full_success)+(b.full_failed?' !':'');
   const partial='KeePass '+day(b.partial_date)+(b.partial_failed?' !':'');
   const estimate=b.headroom!=null;
   const margin=estimate?Math.abs(b.headroom).toFixed(1).replace('.',',')+(b.headroom<0?' МБ сверх лимита':' МБ запаса'):
             b.full_pct==null?'':b.full_pct+'% лимита';
   const tip=estimate?'Оценка от '+b.estimate_date+' для одной полной копии':'Доля лимита последней проверенной полной копии';
   backupLine(full+'   ·   '+partial,failed?'Сбой копирования':margin,
              failed||(estimate?Boolean(b.low_margin):b.full_pct>=90),
              [tip,margin,failed?'Проверь журнал копирования':''].filter(Boolean).join(' · '));
  }catch(e){deviceSync=false;systemLine('Нет данных','Проверь службы',true);console.error(String(e));}});
 }
 refreshSystem();
 const systemRefreshId=GLib.timeout_add(GLib.PRIORITY_DEFAULT,3000,()=>{refreshSystem();return GLib.SOURCE_CONTINUE;});
 app.connect('shutdown',()=>GLib.source_remove(systemRefreshId));
 const refreshId=GLib.timeout_add(GLib.PRIORITY_DEFAULT,1000,()=>{refreshVolume();refreshBrightness();return GLib.SOURCE_CONTINUE;});
 app.connect('shutdown',()=>GLib.source_remove(refreshId));
 const footer=box(false,8);
 footer.set_margin_start(16);footer.set_margin_end(16);
 const themeCommand=H+'/.local/bin/desktop-theme';
 const themes=[['tiffany','Black Tiffany'],['mono','Black Silver']];
 const themeTitle=caption('preferences-color','Тема');
 const themeLabel=themeTitle.get_children()[1];
 themeTitle.set_size_request(120,-1);footer.pack_start(themeTitle,false,false,0);
 const themeButtons=themes.map(([mode,name])=>{
  const button=new Gtk.Button({label:name});
  button.get_style_context().add_class('theme');
  button.set_sensitive(false);
  button.connect('clicked',()=>{
   themeButtons.forEach(b=>b.set_sensitive(false));
   themeLabel.set_text('Смена…');
   request([themeCommand,mode],()=>refreshTheme(),err=>refreshTheme(err));
  });
  footer.pack_start(button,false,false,0);
  return button;
 });
 function refreshTheme(error=''){
  request([themeCommand,'status'],mode=>{
   css.load_from_path(H+'/.config/panel-lab/dashboard.css');
   themeLabel.set_text(error?'Ошибка':'Тема');
   themeLabel.set_tooltip_text(error||null);
   themes.forEach(([id],i)=>{
    const style=themeButtons[i].get_style_context();
    if(mode===id)style.add_class('selected');else style.remove_class('selected');
    themeButtons[i].set_tooltip_text(mode===id?'Текущая тема':null);
    themeButtons[i].set_sensitive(mode!==id);
   });
  },err=>{themeLabel.set_text('Ошибка');themeLabel.set_tooltip_text(err);});
 }
 refreshTheme();
 const power=iconButton('system-shutdown','Питание');power.get_style_context().add_class('power');power.connect('clicked',()=>action('power'));footer.pack_end(power,false,false,0);main.pack_start(footer,false,false,0);
 modeLine('');win.show_all();mute.grab_focus();

});
app.run([]);
