# Build with fontTools in this directory. i3lock mode 1 supplies English or Russian.
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen
fb=FontBuilder(1000,isTTF=True)
fb.setupGlyphOrder(['.notdef','blank','EN','RU'])
fb.setupCharacterMap({**{ord(c):'blank' for c in 'nglishua '},69:'EN',82:'RU'})
shapes={
'E':[[(70,0),(510,0),(510,88),(168,88),(168,316),(465,316),(465,404),(168,404),(168,632),(510,632),(510,720),(70,720)]],
'N':[[(65,0),(160,0),(160,530),(430,0),(535,0),(535,720),(440,720),(440,190),(170,720),(65,720)]],
'R':[[(70,0),(168,0),(168,286),(292,286),(450,0),(562,0),(392,300),(481,353),(526,435),(526,569),(478,661),(367,720),(70,720)],[(168,375),(168,632),(344,632),(401,602),(428,549),(428,458),(401,404),(344,375)]],
'U':[[(65,720),(65,170),(100,76),(188,10),(300,-10),(412,10),(500,76),(535,170),(535,720),(437,720),(437,185),(414,125),(365,91),(300,80),(235,91),(186,125),(163,185),(163,720)]]}
glyphs={}
for name in ['.notdef','blank','EN','RU']:
    pen=TTGlyphPen(None)
    for i,c in enumerate(name if len(name)==2 else ''):
        for points in shapes[c]:
            for j,(x,y) in enumerate(points):
                (pen.lineTo if j else pen.moveTo)((x+i*650,y))
            pen.closePath()
    glyphs[name]=pen.glyph()
fb.setupGlyf(glyphs)
fb.setupHorizontalMetrics({'.notdef':(0,0),'blank':(0,0),'EN':(1250,70),'RU':(1250,70)})
fb.setupHorizontalHeader(ascent=820,descent=-180)
fb.setupNameTable(dict(familyName='Eto Lock Codes',styleName='Regular',uniqueFontIdentifier='EtoLockCodes1',fullName='Eto Lock Codes',psName='EtoLockCodes'))
fb.setupOS2(sTypoAscender=820,sTypoDescender=-180,usWinAscent=820,usWinDescent=180)
fb.setupPost()
fb.save('LockCodes.ttf')
