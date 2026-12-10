-- Columna «Personaje» a la derecha de la pantalla de sombreros del juego (WDG_MaskMenu)
-- mientras está abierta para P2. Es una capa propia encima del menú: no toca el
-- widget del juego. Clic en un nombre, o Q / E y LB / RB para cambiar de personaje.
local Panel={}
Panel.__index=Panel

local FONT='/Game/Localization/Fonts/WesternAlphabet/Amorie-Modella-Bold_Font.Amorie-Modella-Bold_Font'
local TEXT={
 title={es='Personaje',en='Character'},
 hint={es='Q / E  ·  LB / RB',en='Q / E  ·  LB / RB'},
 missing={es='Falta el paquete de personajes',en='Character pack not installed'},
}

-- o: live, log, skin (mono_skin), language() -> 'es' | 'en'
function Panel.new(o)
 return setmetatable({o=o,live=o.live,log=o.log or function()end,keys={}},Panel)
end

function Panel:t(key)
 local lang=self.o.language and self.o.language()=='en' and 'en' or 'es'
 return TEXT[key][lang]
end

function Panel:font()
 if not self.live(self.fontObject) then
  self.fontObject=StaticFindObject(FONT)
  if not self.live(self.fontObject) and LoadAsset then pcall(LoadAsset,FONT);self.fontObject=StaticFindObject(FONT) end
 end
 return self.live(self.fontObject) and self.fontObject or nil
end

function Panel:text(tree,label,size)
 local text=StaticConstructObject(StaticFindObject('/Script/UMG.TextBlock'),tree)
 local font=self:font()
 if font then text:SetFont({FontObject=font,Size=size,TypefaceFontName=FName('None')}) end
 text:SetShadowColorAndOpacity({R=0,G=0,B=0,A=.9})
 text:SetShadowOffset({X=1,Y=1})
 text:SetText(FText(label))
 return text
end

function Panel:build(pc)
 local lib=StaticFindObject('/Script/UMG.Default__WidgetBlueprintLibrary')
 -- Mismas clases que la pantalla de logros (game_menu), que ya funcionan en el juego.
 -- UserWidget base y UMG.Button cerraban el juego con un acceso inválido.
 local w=lib:Create(pc,StaticFindObject('/Script/Helios.HeliosMenuWidget'),pc)
 assert(self.live(w),'no se pudo crear la columna de personajes')
 local tree=w.WidgetTree
 if not self.live(tree) then
  tree=StaticConstructObject(StaticFindObject('/Script/UMG.WidgetTree'),w)
  w.WidgetTree=tree
 end
 local function new(class) return StaticConstructObject(StaticFindObject('/Script/UMG.'..class),tree) end
 local root=new('CanvasPanel')
 tree.RootWidget=root
 local column=new('VerticalBox')
 local slot=root:AddChildToCanvas(column)
 slot:SetAnchors({Minimum={X=.79,Y=.28},Maximum={X=.97,Y=.78}})
 slot:SetOffsets({Left=0,Top=0,Right=0,Bottom=0})
 local function add(widget,pad)
  local s=column:AddChildToVerticalBox(widget)
  s:SetPadding({Left=0,Top=pad or 0,Right=0,Bottom=0})
  s:SetHorizontalAlignment(2) -- centro
  return s
 end
 local panel={widget=w,rows={}}
 panel.title=self:text(tree,self:t('title'),34)
 add(panel.title)
 for _,c in ipairs(self.o.skin.characters) do
  local button=StaticConstructObject(StaticFindObject('/Script/Helios.HeliosButton'),tree)
  local label=self:text(tree,c.label,26)
  button:SetContent(label)
  add(button,14)
  panel.rows[#panel.rows+1]={id=c.id,button=button,text=label}
 end
 panel.hint=self:text(tree,self:t('hint'),16)
 add(panel.hint,22)
 self.panel=panel
 return panel
end

function Panel:refresh()
 local p=self.panel
 if not p then return end
 local skin=self.o.skin
 local selected=skin:selected()
 local missing=false
 for _,r in ipairs(p.rows) do
  local ok=skin:available(r.id)
  if not ok then missing=true end
  local alpha=r.id==selected and 1 or (ok and .45 or .18)
  pcall(function() r.text:SetColorAndOpacity({SpecifiedColor={R=1,G=1,B=1,A=alpha},ColorUseRule=0}) end)
 end
 pcall(function() p.title:SetText(FText(self:t('title'))) end)
 pcall(function() p.hint:SetText(FText(missing and self:t('missing') or self:t('hint'))) end)
 pcall(function() p.title:SetColorAndOpacity({SpecifiedColor={R=1,G=1,B=1,A=1},ColorUseRule=0}) end)
 pcall(function() p.hint:SetColorAndOpacity({SpecifiedColor={R=1,G=1,B=1,A=.6},ColorUseRule=0}) end)
end

function Panel:show(pc)
 if self.shown then return true end
 local ok,err=pcall(function()
  if not (self.panel and self.live(self.panel.widget)) then self:build(pc) end
  self:refresh()
  self.panel.widget:AddToViewport(9500)
 end)
 if not ok then self.log('Columna de personajes: '..tostring(err)) return false end
 self.shown=true
 self.log('Columna de personajes abierta')
 -- Las teclas que ya estaban pulsadas al abrir no cuentan.
 self.keys={}
 return true
end

function Panel:hide()
 if not self.shown then return end
 self.shown=false
 local p=self.panel
 if p and self.live(p.widget) then pcall(function() p.widget:RemoveFromParent() end) end
end

function Panel:edge(name,down)
 local was=self.keys[name]
 self.keys[name]=down
 return down and not was and was~=nil
end

-- down(key): tecla o botón del mando pulsado. Devuelve el id elegido si cambió.
function Panel:tick(down)
 if not self.shown then return nil end
 local skin=self.o.skin
 local before=skin:selected()
 local chosen
 for _,r in ipairs(self.panel and self.panel.rows or {}) do
  local ok,pressed=pcall(function() return r.button:IsPressed() end)
  if self:edge('row'..r.id,ok and pressed or false) and skin:available(r.id) then chosen=r.id end
 end
 local nextKey=self:edge('next',down('E') or down('Gamepad_RightShoulder'))
 local prevKey=self:edge('prev',down('Q') or down('Gamepad_LeftShoulder'))
 if not chosen and (nextKey or prevKey) then
  -- Salta los personajes cuyo paquete no está instalado.
  for _=1,#skin.characters do
   local id=skin:step(nextKey and 1 or -1)
   if skin:available(id) then chosen=id break end
  end
  if not chosen then skin:choose(before) end
 end
 if chosen then skin:choose(chosen) end
 if skin:selected()~=before then
  self:refresh()
  return skin:selected()
 end
end

return Panel
