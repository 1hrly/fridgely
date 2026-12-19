"""Generate the Fridgely grocery SVGs and type-checked Swift lookup. No dependencies."""
import json
import re
import sys
from pathlib import Path
from xml.etree import ElementTree

app = Path(__file__).resolve().parents[1] / 'ios/Fridgely'
catalog = app / 'Assets.xcassets/Icons'
palette = dict(zip(
    'ink pine teal mint foam green lime pear coral red berry pink orange gold sun cream blue lake sky ice plum grape lilac nut toast sand white'.split(),
    '083F3D 147565 28AF8F 83E6BE D6F9E8 57BD65 BCF05B 92DA46 FF735C E84451 B62A50 FFA193 F58B39 FFBD36 FFE27B FFF3D0 3767CC 6099EF A5DFFF E3F6FF 52459A 8567DA C3ABFF 91472C D77A3B FFC783 FFFFFF'.split()))

def col(c):
    return '#' + palette.get(c, c)

def p(c, d):
    return f'<path fill="{col(c)}" d="{d}"/>'

def l(c, w, d):
    return f'<path fill="none" stroke="{col(c)}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round" d="{d}"/>'

def r(c,x,y,w,h,a):
    return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{a}" fill="{col(c)}"/>'

def e(c,x,y,a,b=None):
    return f'<ellipse cx="{x}" cy="{y}" rx="{a}" ry="{b or a}" fill="{col(c)}"/>'

def g(t,*items):
    return f'<g transform="{t}">\n' + '\n'.join(items) + '\n</g>'

groups = {}
aliases = {}
drawings = {}
def add(names, *parts):
    keys = names.split('|')
    name = ''.join(keys[0].title().split())
    body = '\n  '.join(parts)
    assert body not in drawings.values() and name not in drawings, name
    drawings[name] = body
    groups.setdefault(group, []).append(name)
    for key in keys:
        plural = (key[:-1]+'ies' if key.endswith('y') and key[-2] not in 'aeiou' else
                  key+'es' if key.endswith(('ch','sh','s','x','tomato','potato')) else key+'s')
        for term in ((key,) if key.endswith(('s','water','juice','milk','tea')) else (key, plural)):
            assert aliases.setdefault(term, name) == name, term

def rot(angle,*parts):
    return g(f'rotate({angle} 32 32)',*parts)

def ring(c,n,rad,rx,ry,y=32):
    return ''.join(rot(i*360//n,e(c,32,y-rad,rx,ry)) for i in range(n))

leaf = p('green','M31 16Q31 2 51 5Q50 18 31 16')
stem = l('pine',4,'M31 20Q32 12 26 8') + leaf
shine = l('cream',3.5,'M16 32Q17 25 23 24')
group = 'Fruit'
add('pomegranate|anar|pomogrenate|pomogenrete|pomegranite',
    p('red','M23 17L19 5L29 10L34 3L38 10L46 6L41 18'),
    e('berry',32,36,26,24),e('red',30,34,24,22),e('cream',32,36,20),
    l('sand',3,'M32 16V36L15 46M32 36L48 46'),
    *(e(c,x,y,3.5,4) for x,y,c in [(23,25,'coral'),(18,34,'red'),(26,35,'berry'),(40,25,'red'),(38,34,'coral'),(46,35,'berry'),(32,43,'red'),(26,49,'coral'),(39,48,'berry')]))
for names,skin,flesh,center in [
    ('lime|kagzi nimbu','green','lime','cream'),('grapefruit','gold','coral','cream'),
    ('blood orange','orange','berry','pink'),('pomelo','pear','pink','cream'),
    ('sweet lime|mosambi|mausambi','pear','sun','white'),('yuzu','gold','sun','cream'),
    ('calamansi','pine','gold','cream'),('bergamot','green','sun','white')]:
    add(names,e(skin,32,33,28),e('cream',32,33,23),e(flesh,32,33,20),
        *(rot(i*45,l(center,2.5,'M32 32V12')) for i in range(8)),e(center,32,32,4),leaf)
for names,skin,lit,pit in [
    ('plum|aloo bukhara','plum','grape','sand'),('apricot|khubani','orange','gold','nut'),
    ('nectarine','red','coral','gold'),('persimmon','orange','gold','cream'),
    ('mandarin','orange','gold','sun'),('tangerine','coral','orange','cream'),
    ('clementine','gold','sun','white'),('green apple','green','pear','cream'),
    ('loquat','toast','gold','nut'),('jujube|ber','nut','coral','cream'),
    ('amla|indian gooseberry','green','lime','white'),('olive','pine','green','red')]:
    add(names,stem,e(skin,32,36,25,23),e(lit,29,34,22,20),shine,
        e(pit,42,38,6,10) if pit in ('nut','red','sand') else l(pit,2.5,'M37 20Q51 34 37 51'))
for names,skin,flesh,seeds in [
    ('guava|amrud','green','pink','cream'),('passion fruit|passionfruit','plum','gold','ink'),
    ('dragon fruit|pitaya','red','white','ink'),('pink dragon fruit','green','berry','white'),
    ('papaya|papita','gold','orange','ink'),('cantaloupe|muskmelon|kharbuja','toast','sand','cream'),
    ('honeydew','green','lime','cream'),('galia melon','gold','lime','white'),
    ('coconut|nariyal','nut','white','ice'),('fig|anjeer','plum','coral','sun'),
    ('prickly pear','green','red','cream'),('sapodilla|chikoo|chiku','nut','sand','ink'),
    ('custard apple|sitaphal|cherimoya','green','cream','nut'),('feijoa','pine','mint','cream'),
    ('golden kiwi','nut','sun','ink'),('quince','gold','cream','nut'),
    ('tamarillo','red','orange','berry'),('mangosteen','plum','lilac','white')]:
    long = skin in ('gold','red','green')
    base = e(skin,32,33,24 if long else 27,29 if long else 26)
    if 'dragon' in names:
        base = ring('pear',7,25,6,7)+base
    elif 'fig' in names or 'papaya' in names:
        base = p(skin,'M8 40Q8 28 32 2Q56 26 56 40Z')+base
    add(names,base,e(flesh,32,33,18 if long else 21,21),
        ring(seeds,7,9,4 if names=='mangosteen' else 2.2,7 if names=='mangosteen' else 3.8,33),
        e(seeds,32,33,4),l('white',3,'M18 26L21 22'))
for names,dark,light,n in [
    ('raspberry','berry','red',4),('blackberry','ink','plum',4),('mulberry|shahtoot','plum','grape',5),
    ('boysenberry','berry','grape',4),('cloudberry','orange','gold',3),('gooseberry','green','pear',3),
    ('cranberry','berry','coral',3),('red currant|redcurrant','red','coral',4),
    ('black currant|blackcurrant','plum','grape',3),('elderberry','ink','grape',5),
    ('acai','plum','lilac',4),('lychee|litchi','red','pink',3),('longan','toast','sand',3),
    ('rambutan','red','orange',3),('jamun|java plum','ink','plum',3),
    ('date|khajur','nut','toast',3),('raisin|kishmish','nut','gold',4),
    ('green grapes|green grape','green','lime',5),('red grapes|red grape','berry','red',5)]:
    radius = 12 if n==3 else 8 if n==4 else 6
    parts=[]
    for j in range(n):
        for i in range(n-j):
            x=32+(2*i-(n-j-1))*(radius-2)
            y=22+j*(30//(n-1))
            parts.extend([e(dark,x,y,radius),e(light,x-1,y-2,radius-2),e('cream',x-3,y-4,1.6)])
    add(names,*parts,stem)
add('star fruit|starfruit|carambola',p('green','M32 2L41 22L62 24L46 40L51 61L32 50L13 61L18 40L2 24L23 22Z'),
    ring('sun',5,12,8,15),e('gold',32,32,8),ring('nut',5,6,1,2))
add('jackfruit|kathal',stem,e('green',30,35,24,25),ring('lime',12,20,3,4),e('cream',33,35,17),ring('gold',6,10,5,7))
add('durian',ring('pine',12,23,5,8),e('green',32,32,23),e('cream',32,32,19),e('sun',25,31,7,14),e('gold',39,35,6,11))
add('plantain',p('pine','M6 45Q43 50 48 9L55 8Q64 60 9 56Z'),p('pear','M10 45Q45 48 49 12Q51 50 10 52Z'),l('nut',5,'M50 11L53 5'))
add('tamarind|imli',l('nut',19,'M15 16Q13 46 48 49'),*(e('toast',x,y,10) for x,y in [(15,15),(18,30),(31,42),(47,47)]),leaf)

group = 'Vegetable'
for names,c,d,shape in [
    ('spinach|palak','green','pine',0),('kale','pine','ink',1),('lettuce|romaine','pear','green',2),
    ('arugula|rocket','green','teal',1),('basil|tulsi','green','pine',2),
    ('mint|pudina','mint','teal',1),('coriander|cilantro|dhania','green','pine',3),
    ('parsley','teal','pine',3),('fenugreek|methi','pear','pine',3),
    ('dill','teal','pine',4),('rosemary','pine','teal',4),('thyme','green','pine',4),
    ('sage','mint','pine',0),('bok choy|pak choi','pine','foam',2),
    ('swiss chard|chard','pine','coral',0),('mustard greens|sarson','pear','green',1),
    ('watercress','green','mint',3),('curry leaves|curry leaf|kadi patta','pine','green',4),
    ('collard greens','teal','mint',0),('sorrel','green','lime',0)]:
    blade=[p(c,'M32 43Q6 25 32 5Q58 25 32 43'),
           ''.join(e(c,x,y,8) for x,y in [(32,12),(23,20),(41,20),(26,30),(38,30),(32,37)]),
           e(c,32,23,13,19),e(c,32,14,10)+e(c,23,23,8)+e(c,41,23,8),
           ''.join(g(f'rotate({a} 32 {y})',e(c,32,y-8,4,10)) for y in [20,31,42] for a in (-45,45))][shape]
    add(names,*(g(f'rotate({a} 32 54)',blade,l(d,4,'M32 57V18')) for a in [-26,26,0]))
for names,c,d,wide in [
    ('radish','red','coral',20),('beetroot|beet|chukandar','berry','red',22),
    ('turnip|shalgam','grape','cream',20),('daikon|mooli','sky','white',11),
    ('parsnip','sand','cream',13),('rutabaga|swede','plum','sun',21),
    ('sweet potato|shakarkand','berry','toast',14),('yam|suran','nut','sand',15),
    ('taro|arbi','nut','lilac',16),('shallot','berry','pink',12),
    ('red onion','plum','lilac',22),('white onion','sand','white',22),
    ('fennel','mint','foam',17),('celeriac','toast','cream',22)]:
    add(names,*(rot(a,l('green',6,'M32 22V6')) for a in [-23,0,23]),
        p(c,f'M32 61Q{32-wide*2} 17 32 15Q{32+wide*2} 17 32 61'),
        e(c,32,34,wide,18),e(d,30,36,wide-3,15),l('cream',3,'M26 31L29 28'))
for names,c,d,wide in [
    ('zucchini|courgette','pine','green',10),('bottle gourd|lauki|dudhi','green','lime',12),
    ('ridge gourd|turai|tori','pine','pear',9),('bitter gourd|karela|bitter melon','green','pear',11),
    ('okra|bhindi|ladies finger','green','lime',6),('leek','foam','teal',8),
    ('spring onion|scallion|green onion','mint','green',5),('asparagus','teal','pear',5),
    ('celery','green','mint',7),('green bean|french bean|string bean','pine','green',4),
    ('drumstick pod|moringa','pine','pear',4),('snake gourd','teal','mint',8),
    ('ivy gourd|tindora','green','lime',8),('yellow squash','gold','sun',11),
    ('snow pea|snap pea','green','lime',9),('chives','pine','green',3)]:
    shapes=[]
    for x in ([22,34,46] if wide<8 else [32]):
        shapes.extend([r(c,x-wide,10,wide*2,47,wide),l(d,3,f'M{x-2} 18V48'),r('pine',x-4,5,8,10,3)])
        if names.startswith(('bitter','snow','asparagus')):
            shapes.extend(e(d,x+3,y,3) for y in range(18,49,8))
    add(names,rot(35,*shapes))
for names,c,d in [('cauliflower|gobi|phool gobi','sand','cream'),('cabbage|patta gobi','green','lime'),
                  ('red cabbage|purple cabbage','plum','lilac'),('brussels sprouts|brussels sprout','pine','pear'),
                  ('artichoke','pine','mint'),('romanesco','teal','lime')]:
    add(names,e(c,32,31,25),ring(d,8,15,10,11),e(d,32,29,15),
        p('green','M5 32Q24 33 33 58Q10 60 5 32'),p('pine','M59 32Q40 33 31 58Q54 60 59 32'),
        l(c,3,'M23 32Q22 18 37 20Q45 22 42 32'))
for names,c,d in [('green chilli|green chili','pine','green'),('chilli|chili|red chilli|red chili|mirch|chillies','berry','red'),
                  ('jalapeno','green','pear'),('cayenne','red','orange'),('banana pepper','orange','gold')]:
    add(names,p(c,'M5 56Q32 47 33 20Q37 8 53 16Q64 49 5 56'),p(d,'M8 55Q33 46 33 20Q45 12 47 22Q47 44 8 55'),
        l('pine',5,'M42 18Q42 7 54 6'),l('cream',3,'M40 25L37 31'))
for names,c,d in [('yellow bell pepper|yellow capsicum','orange','sun'),('green bell pepper|green capsicum','pine','pear'),
                  ('orange bell pepper','red','orange'),('red bell pepper|red capsicum','berry','coral')]:
    add(names,stem,r(c,7,16,50,38,14),r(d,17,15,28,44,13),l('cream',3,'M24 30V24'))
add('ginger|adrak',l('toast',16,'M13 41L48 25M23 33L21 18M37 33L44 48'),
    l('sand',11,'M12 38L49 22M21 34L19 18M35 32L42 47'),e('sun',48,22,6))
add('turmeric|haldi',rot(35,r('toast',19,6,19,52,9),r('orange',23,6,15,52,8),e('gold',31,9,8,5),r('gold',39,21,12,31,6)))
add('lotus root',e('toast',31,34,27),e('cream',32,31,26),ring('sand',8,16,4,6),e('toast',32,32,4))
add('butternut squash',rot(28,r('toast',29,2,6,13,2),r('gold',19,8,26,42,12),e('orange',32,41,20),e('sun',32,41,14),ring('cream',6,7,2,4,41)))

group = 'Protein'
for names,c,d,shape in [
    ('beef','berry','red',0),('pork','coral','pink',0),('lamb','berry','coral',1),
    ('mutton','nut','red',1),('goat|goat meat','berry','red',1),('veal','toast','pink',1),
    ('venison|deer','nut','berry',0),('buffalo meat|bison','nut','red',0),
    ('ribeye|rib eye','red','coral',0),('sirloin','nut','coral',0),
    ('brisket','nut','toast',2),('pork chop','red','pink',1),
    ('chicken breast','toast','sand',0),('turkey breast','orange','sand',2),
    ('duck breast','berry','pink',2),('ham','red','pink',0),
    ('pork belly','red','pink',2),('bacon','berry','coral',2),
    ('prosciutto','coral','pink',2),('pancetta','berry','red',2),
    ('chicken thigh','toast','sand',1),('lamb chop','berry','pink',1),
    ('salmon fillet','orange','coral',2),('tuna steak','berry','red',3),
    ('beef ribs|short ribs','nut','toast',4),('pork ribs|spare ribs|ribs','berry','coral',4)]:
    if shape==0:
        add(names,rot(-26,r(c,6,14,52,40,18),r('cream',6,10,52,39,17),r(d,10,14,44,31,15),
            e(c,39,29,10,11),l('cream',3,'M22 16Q32 30 22 42M14 25L20 32')))
    elif shape==1:
        add(names,rot(40,r('cream',28,27,9,31,3),e('sand',29,55,6),e('sand',37,55,6),
            e(c,32,26,21,22),e(d,31,24,17,18),e('cream',35,31,7),e('sand',35,31,3),
            l('cream',3,'M20 20L25 15')))
    elif shape==2:
        strip = p(c,'M7 16Q20 10 33 16T57 16V29Q45 34 32 29T7 29Z')+l(d,6,'M10 20Q21 16 33 21T54 21')+l('cream',2,'M10 24Q21 20 33 25T54 25')
        add(names,rot(-23,strip,g('translate(0 17)',strip)))
    else:
        add(names,rot(-22,r(c,6,17,52,35,9),r(d,6,12,52,34,9),
            *(l('sand' if shape==4 else 'cream',4,f'M{x} 16l-5 13 5 13') for x in [19,30,41,52])))
for names,c,d in [('turkey','nut','toast'),('duck','berry','toast'),('quail','toast','gold'),
                  ('goose','nut','sand'),('roast chicken|whole chicken','orange','gold')]:
    add(names,e(c,33,37,25,19),e(d,31,33,24,18),p(c,'M22 24Q12 45 44 40Q24 39 22 24'),
        *(rot(a,l('cream',6,'M37 25L44 7'),e('sand',44,7,5),e(c,37,24,8,11)) for a in [-40,15]))
for names,c,d in [('sausage|hot dog|frankfurter','nut','coral'),('chorizo','berry','red'),
                  ('chicken sausage','toast','sand'),('bratwurst','nut','sand'),('kielbasa','nut','toast')]:
    add(names,l(c,17,'M14 46Q9 10 39 16Q56 20 49 45'),l(d,10,'M13 43Q11 14 34 15Q54 16 48 42'),
        l('cream',3,'M13 27L23 30M21 16L27 23M45 22L50 17'),e(c,15,55,5,3),e(c,48,54,5,3))
for names,c,d,n in [('salami','berry','coral',2),('pepperoni','red','orange',3),
                    ('meatball|kofta','nut','toast',3),('burger patty|beef patty','nut','berry',2),
                    ('chicken nugget|nugget','toast','gold',3),('scallop','sand','cream',3)]:
    add(names,*(e(c,x,y,17,15)+e(d,x,y-3,16,14)+e('cream',x-6,y-7,3)+e(c,x+6,y,3)+e(c,x-4,y+5,2)
                for x,y in ([(39,23),(23,40)] if n==2 else [(21,24),(43,24),(32,43)])))
for names,c,d in [('ground beef|minced beef|beef mince|mince|keema','berry','coral'),
                  ('ground chicken|chicken mince','orange','sand'),('ground pork|pork mince','red','pink'),
                  ('ground turkey|turkey mince','toast','pink'),('ground lamb|lamb mince','berry','red')]:
    add(names,r('sky',4,10,56,46,9),r('ice',5,8,54,44,8),r(c,10,13,44,34,7),
        *(l(d,4,f'M{x} 18q7 2 1 11t0 13') for x in range(15,51,7)))
for names,c,d,h,mark in [
    ('salmon','berry','coral',15,0),('tuna','blue','lake',16,1),('trout','pine','mint',13,0),
    ('cod','teal','foam',16,1),('tilapia','plum','lilac',19,1),('sardine','blue','sky',10,0),
    ('mackerel','pine','teal',12,1),('pomfret','lake','ice',22,0),('rohu','blue','mint',16,0),
    ('hilsa|ilish','teal','sky',14,1),('snapper','red','pink',17,1),
    ('anchovy','plum','sky',8,0),('herring','blue','ice',12,1),('sea bass|seabass','ink','mint',18,1),
    ('catfish','plum','lake',11,0),('swordfish','blue','sky',14,1),('haddock','teal','ice',13,0)]:
    add(names,p(c,'M20 26L33 8L43 25M43 31L60 18L57 32L60 46L43 36'),
        e(c,27,33,23,h),e(d,26,31,22,h-2),e('white',15,30,5),e('ink',14,30,3),
        p(c,'M25 32Q34 31 36 41Q26 40 25 32'),
        *(l(c,2,f'M{x} {35-h}l-2 6') if mark else e(c,x,30-h//3,1.7) for x in [28,34,40]))
add('crab',*(rot(a,l('red',4,'M10 32L54 32')) for a in [-25,0,25]),e('red',32,34,20,15),
    e('coral',32,31,19,13),e('ink',25,25,3),e('ink',39,25,3),
    *(g(t,p('red','M12 28Q0 19 9 7L14 16L20 8Q27 21 12 28')) for t in ['translate(0 0)', 'translate(64 0) scale(-1 1)']))
add('lobster',l('berry',5,'M10 15Q12 32 32 31Q51 31 54 15'),e('red',11,14,9,11),e('red',53,14,9,11),
    e('red',32,53,15,7),*(e('coral',32,y,11,8) for y in [45,36,27,18]),e('ink',27,15,2),e('ink',37,15,2))
for names,c,d,n in [('octopus','plum','grape',5),('squid|calamari','berry','pink',4),('cuttlefish','toast','sand',3)]:
    add(names,*(l(c,5,f'M32 30Q{x} 39 {x} 52') for x in range(8,57,48//(n-1))),
        e(c,32,25,19,21),e(d,30,24,17,20),e('ink',24,29,3),e('ink',38,29,3),shine)
for names,c,d in [('mussel','ink','lake'),('oyster','teal','cream'),('clam','plum','pink')]:
    add(names,rot(30,e(c,32,32,20,28),e(d,32,30,15,22),e('sand',32,35,10,14),e('white',28,30,4)))

for names,c,d in [('chicken kebab|chicken tikka','orange','gold'), ('beef kebab|kebab|kabab','nut','toast'),
                  ('lamb kebab','berry','red'), ('pork skewer','red','pink'), ('chicken satay','toast','sand'),
                  ('seekh kebab','nut','red'), ('tandoori chicken','red','orange')]:
    add(names,rot(42,l('nut',4,'M32 3V62'),
        *(r(c,19,y,26,13,5)+r(d,21,y,17,9,4)+r('green',22,y+12,20,4,2) for y in (6,22,38))))
for names,c,d in [('chicken wing|wing','toast','gold'), ('turkey wing','nut','sand'),
                  ('buffalo wing','red','orange'), ('duck leg','nut','coral'),
                  ('turkey leg|turkey drumstick','nut','toast'), ('chicken leg|chicken drumstick','orange','gold'),
                  ('lamb shank','berry','coral'), ('pork shank|ham hock','berry','pink')]:
    add(names,rot(-40,r('sand',27,27,10,28,4),e('cream',27,53,6),e('cream',37,53,6),
        p(c,'M12 19C12 0 52 0 52 19Q51 42 32 42Q13 42 12 19'),
        e(d,29,20,15,13),l('cream',3,'M19 21Q19 14 27 13')))
group = 'Drink'
def badge(source):
    if source in drawings:
        return drawings[source]
    path = catalog / f'Icon{source}.imageset/Icon{source}.svg'
    return path.read_text().split('>',1)[1].split('</svg>')[0].strip()

# The profiles below also supply the miniature ingredients on waters and juices.
def refine(name, *parts):
    assert name in drawings
    drawings[name] = '\n  '.join(parts)

refine('Date', *(g(f'translate({x} {y}) rotate({a})',r('nut',-10,-20,20,40,10),
                   r('toast',-8,-18,13,33,7),l('nut',3,'M0 -10Q-4 0 0 11'),e('gold',0,-17,5,3))
                 for x,y,a in [(18,27,25),(43,36,19)]))
refine('Lychee',stem,e('berry',22,32,18),e('red',20,30,16),e('red',40,40,20),
       e('pink',40,38,18),e('cream',40,36,15),e('nut',42,36,7,10),e('sand',40,32,2),
       *(e('pink',x,y,2) for x,y in [(13,27),(18,21),(20,32),(13,36),(26,23)]))
refine('Longan',stem,e('toast',22,33,18),e('sand',20,30,16),e('toast',41,40,18),
       e('cream',41,39,14),e('ink',41,39,9),e('white',38,36,3))
refine('Rambutan',ring('red',15,24,3,7),e('berry',32,32,23),e('red',31,31,21),
       e('cream',32,32,15,18),e('sand',34,32,7,12),e('white',29,26,3))
refine('Cranberry',stem,*(e('berry',x,y,15)+e('red',x-2,y-2,13)+e('pink',x-6,y-7,4)
                          for x,y in [(21,29),(44,28),(33,45)]))
refine('Gooseberry',stem,e('green',32,36,24),e('lime',31,34,22),
       l('green',2,'M32 15Q8 33 32 56Q56 33 32 15M32 15V56'),shine)
refine('Fig',p('plum','M30 3Q32 13 14 24C-17 66 81 78 51 24Q37 12 36 3Z'),
       p('cream','M32 16Q27 24 19 30C-2 58 69 67 46 28Z'),
       p('red','M32 23Q12 42 26 49Q53 56 40 32Z'),
       *(e('sun',x,y,1.6) for x,y in [(29,35),(36,32),(25,41),(32,40),(39,39),(34,46)]))
refine('Coconut',e('nut',29,30,25),e('toast',26,28,21),e('nut',18,20,4),e('nut',28,16,3),e('nut',25,26,3),
       rot(28,e('nut',42,39,20,17),e('sand',42,36,20,15),e('white',42,36,17,12),e('ice',42,38,12,7)))
refine('GreenApple',badge('Apple').replace('#E84451','#147565').replace('#FF735C','#92DA46'))
refine('Olive',stem,rot(35,e('pine',31,36,15,23),e('green',30,34,13,20),
       e('pear',31,20,10,7),e('red',31,20,7,5),l('lime',3,'M23 31V39')))
refine('Papaya',p('orange','M28 7Q40 -2 47 19C80 62 10 76 8 44Q8 30 28 7'),
       p('gold','M30 10Q38 5 44 24C67 55 17 68 13 44Q10 30 30 10'),
       rot(18,e('coral',33,34,13,20),*(e('ink',x,y,3) for x,y in [(31,21),(35,27),(29,29),(29,36),(36,35),(33,42),(38,42),(30,46)])))
refine('Guava',stem,e('green',29,35,24),e('lime',26,32,20),e('green',40,39,21),e('cream',40,39,18),
       e('pink',40,39,15),g('translate(8 7)',ring('cream',6,7,1.5,2.5)),e('red',40,39,3))
refine('Persimmon',e('orange',32,36,27,22),e('gold',29,32,23,17),
       p('green','M32 13Q16 4 10 11L22 19L18 29L33 22L47 28L43 18L53 11Q43 5 32 13'),e('pine',32,15,5))
refine('Cauliflower',p('green','M3 28Q7 55 31 61Q58 53 61 28Q34 48 3 28'),
       *(e('sand',x,y,12)+e('cream',x,y-2,11) for x,y in [(16,29),(24,19),(40,19),(48,29),(32,31)]),
       p('pear','M7 35Q30 39 35 58Q11 53 7 35'),p('pine','M57 35Q34 39 29 58Q53 53 57 35'))
refine('Ginger',l('toast',15,'M11 49L45 14M23 37L14 21M34 26L52 35'),
       l('sand',11,'M10 47L44 13M23 35L14 20M34 24L52 33'),e('sun',44,13,6),e('sun',52,33,5))
refine('SweetPotato',rot(38,e('berry',24,28,14,24),e('red',21,26,10,20),l('pink',3,'M17 19V26')),
       e('berry',42,43,17,16),e('gold',42,40,15,13),e('orange',42,40,10,9))
refine('BottleGourd',rot(32,l('pine',5,'M32 14V5'),r('green',23,10,18,37,8),
       e('green',32,43,15,17),e('lime',29,42,11,15),r('lime',24,12,11,35,5),l('cream',2,'M28 19V30')))
refine('Asparagus',*(g(f'translate({x} 0)',l('green',6,'M0 23V56'),p('pine','M0 4Q-15 24 0 26Q15 24 0 4'),
                      l('pear',2,'M-4 15L0 20L4 15M-3 33L0 37L3 33')) for x in [15,32,49]),r('gold',10,40,44,6,2))
refine('BitterGourd',rot(30,e('pine',32,32,13,27),*(e('green',x,y,4) for x in [22,42] for y in range(19,48,6)),
       *(e('pear',32,y,3,4) for y in range(12,55,8))))
refine('Artichoke',l('green',8,'M32 50V58'),p('pine','M32 3Q-14 49 32 54Q76 49 32 3'),
       *(g(f'translate({x} {y})',p(c,'M0 0Q-18 18 0 24Q18 18 0 0')) for x,y,c in
         [(20,13,'green'),(44,13,'green'),(32,16,'pear'),(17,25,'teal'),(47,25,'teal'),(32,29,'green')]))
refine('BrusselsSprouts',*(e('green',x,y,16)+e('pear',x-2,y-3,12)+l('pine',2,f'M{x-10} {y-4}q4 9 19 10')
                             for x,y in [(20,22),(44,23),(32,43)]))
refine('RedOnion',stem,e('plum',26,34,22),e('grape',23,31,19),
       *(e(c,40,39,radius) for c,radius in zip(['plum','lilac','cream','grape','white'],[21,18,15,11,7])))
refine('SpringOnion',*(g(f'rotate({a} 32 51)',l('pine',7,'M32 9V45'),l('mint',7,'M32 34V49'),
                        e('foam',32,49,6,9)) for a in [-27,0,27]),r('gold',19,34,26,6,3))
refine('Meatball',*(e('nut',x,y,15)+e('toast',x-2,y-2,12)+e('nut',x+2,y,3)+e('sand',x-6,y-6,3)
                     for x,y in [(20,31),(42,23),(40,44)]),leaf)
refine('BurgerPatty',e('nut',32,36,28,17),e('toast',32,30,28,16),
       *(l('nut',3,f'M{x} 21l-10 17') for x in [24,34,44,54]))
refine('ChickenNugget',*(g(f'translate({x} {y}) rotate({a})',r('toast',-13,-10,26,20,8),
       r('gold',-13,-12,24,19,8),e('cream',-6,-6,2),e('orange',5,0,3)) for x,y,a in [(17,22,33),(45,18,-21),(33,44,-14)]))
refine('SalmonFillet',p('plum','M4 37Q14 12 55 12L60 36Q36 35 12 54Z'),
       p('coral','M4 32Q17 10 55 9L59 31Q32 33 11 49Z'),
       l('cream',3,'M14 24L15 34L24 39M26 17L27 28L37 33M39 13L41 24L52 30'))
refine('Swordfish',p('blue','M2 35L23 29Q36 14 50 29L61 19L59 43L50 35Q35 48 22 35Z'),
       p('sky','M21 33H50Q32 44 21 33'),p('blue','M30 26L43 10L42 26'),e('ink',28,30,2))
refine('Squid',p('berry','M32 3Q10 21 19 36H45Q54 21 32 3'),
       p('pink','M32 7Q15 23 23 37H41Q48 24 32 7'),e('ink',27,28,3),e('ink',37,28,3),
       *(l('red',4,f'M32 36Q{x} 40 {x} 56') for x in [13,24,40,51]))
for name,c,d in [('ChickenWing','orange','gold'),('TurkeyWing','nut','sand'),('BuffaloWing','red','coral')]:
    refine(name,l(c,15,'M10 20L34 45L53 17'),l(d,10,'M11 18L33 42L52 15'),
           e(c,21,30,16,13),e(d,20,27,14,11),l('cream',3,'M13 24L20 21'))

# Aggregate berries, strigs and dried fruit must not read as a hanging grape bunch.
def drupes(dark, light, cx, cy, rx, ry, rad, taper=0):
    parts, step, y = [], rad*1.5, cy-ry+rad
    while y <= cy+ry-rad*.5:
        half = rx*max(0, 1-((y-cy)/ry)**2)**.5*(1-taper*(y-cy+ry)/(2*ry))
        n = max(1, int(2*max(0, half-rad*.5)//step)+1)
        for i in range(n):
            x = cx+(i-(n-1)/2)*step
            parts.append(e(dark,round(x,1),round(y,1),rad)+e(light,round(x-rad*.2,1),round(y-rad*.25,1),round(rad*.7,1))
                         +e('cream',round(x-rad*.4,1),round(y-rad*.45,1),round(rad*.2,1)))
        y += step*.85
    return parts

def calyx(x, y, c='green', size=12, angles=(-105,-52,0,52,105)):
    return ''.join(g(f'rotate({a} {x} {y})',p(c,f'M{x} {y}Q{x-4} {y-size/2} {x} {y-size}Q{x+4} {y-size/2} {x} {y}Z'))
                   for a in angles)

refine('Raspberry',e('berry',32,33,21,19),*drupes('red','coral',32,35,22,21,5.5,.4),calyx(32,15),l('pine',3,'M32 14V5'))
refine('Blackberry',e('ink',32,38,16,19),*drupes('ink','plum',32,38,17,21,5.2),calyx(32,17,'pine'),l('pine',3,'M32 16V5'))
refine('Boysenberry',e('berry',32,37,20,20),*drupes('berry','grape',32,37,21,22,6,.15),calyx(32,15,'pear'),l('pine',3,'M32 14V5'))
refine('Mulberry',l('pine',3,'M41 15Q46 7 55 5'),
       rot(28,e('plum',32,36,10,22),*drupes('plum','grape',32,36,11,23,4.5)))
refine('Cloudberry',calyx(32,36,'green',26,(-150,-75,0,75,150)),l('pine',3,'M32 48V61'),
       *drupes('orange','gold',32,30,18,17,6.5))
for name,dark,light in [('RedCurrant','red','coral'),('BlackCurrant','ink','plum')]:
    hanging = [((13,9),(12,22)),((23,7),(23,27)),((34,9),(34,31)),((44,15),(44,38)),((52,24),(52,49))]
    refine(name,l('pine',3,'M5 11Q30 1 57 28'),p('green','M5 11Q0 -1 15 2Q13 12 5 11'),
           *(l('pine',2,f'M{sx} {sy}L{bx} {by}') for (sx,sy),(bx,by) in hanging),
           *(e(dark,bx,by,7)+e(light,bx-1,by-1.5,5.2)+e('cream',bx-3,by-3.5,1.6)+e('nut',bx,by+5.5,1.2)
             for _,(bx,by) in hanging))
refine('Elderberry',l('berry',3,'M32 62V44'),
       *(l('berry',2,f'M32 44L{x} {y}') for x,y in [(12,32),(22,26),(32,22),(42,26),(52,32)]),
       *(e('ink',x,y,3.4)+e('grape',round(x-.6,1),round(y-.8,1),2.1)
         for y,half in [(15,12),(21,21),(27,26),(33,24)]
         for n in [int(2*half//7.2)+1] for x in [round(32+(i-(n-1)/2)*7.2,1) for i in range(n)]))
refine('Acai',p('green','M32 40Q6 30 3 8Q20 12 32 40Q44 12 61 8Q58 30 32 40'),l('pine',2,'M32 40L12 14M32 40L52 14'),
       *(e('ink',x,y,8.5)+e('plum',x-1,y-1,7)+e('lilac',x,y-5,2.4,1.4)+e('cream',x-4,y-2,1.4)
         for x,y in [(15,48),(32,50),(49,48),(23,36),(41,36)]))
refine('Jamun',*(g(f'translate({x} {y}) rotate({a})',l('pine',2.5,'M0 -13V-19'),e('ink',0,0,10,14),
                   e('plum',-2,-1,8,12),e('grape',-4,-5,2.5,4),e('lilac',0,-12,3,1.5))
                 for x,y,a in [(19,32,-22),(45,30,18),(32,46,-4)]))
refine('Raisin',*(g(f'translate({x} {y}) rotate({a})',p('nut','M-9 -1Q-9 -8 -1 -7Q8 -8 9 -1Q10 6 1 7Q-9 8 -9 -1Z'),
                    p('gold','M-7 -1Q-7 -6 -1 -5Q6 -6 7 -1Q7 4 1 5Q-7 6 -7 -1Z'),
                    l('nut',1.6,'M-5 -2Q-1 0 4 -3M-4 2Q0 4 5 1'))
                  for x,y,a in [(16,48,18),(32,50,-8),(48,47,24),(23,36,-28),(41,36,12),(32,23,34)]))

def bottle(cap, liquid, art):
    return (r(cap,23,3,18,9,3),p('lake','M23 12H41Q41 18 48 22Q52 26 52 34V53Q52 61 44 61H20Q12 61 12 53V34Q12 26 16 22Q23 18 23 12'),
            r(liquid,14,25,35,33,7),l('white',3,'M19 28L24 22'),r('white',13,32,38,19,2),art)

drop = p('blue','M32 32Q18 49 32 50Q46 49 32 32')+e('ice',29,44,2)
for names,c,d,art in [
    ('mineral water|spring water','pine','sky',p('teal','M16 48L26 35L32 42L38 33L49 48Z')),
    ('sparkling water|seltzer|soda water|club soda','blue','ice',e('sky',27,44,5)+e('lake',36,38,4)+e('blue',39,46,3)),
    ('still water|plain water|drinking water','lake','sky',drop),
    ('alkaline water','teal','mint',drop+l('green',2,'M42 35V41M39 38H45')),
    ('distilled water|purified water','plum','ice',drop+e('grape',39,37,3)),
    ('tonic water','gold','ice',e('gold',32,41,8)+l('cream',2,'M27 42L37 42M32 36V46')),
    ('electrolyte water|sports drink|electrolyte drink','orange','sky',p('orange','M34 32L22 44H31L28 51L42 39H34Z')),
    ('rose water','red','pink',e('red',32,41,8)+e('pink',34,40,5)+e('berry',33,41,2)),
    ('coconut milk','pine','cream',g('translate(20 29) scale(.38)',badge('Coconut'))),
    ('buttermilk|chaas','green','white',g('translate(19 29) scale(.38)',badge('Mint'))),
    ('lassi','gold','cream',e('gold',32,41,8)+e('cream',29,39,3)),
    ('mango lassi','orange','gold',g('translate(20 29) scale(.38)',badge('Mango'))),
    ('chocolate milk','nut','sand',g('translate(20 29) scale(.38)',badge('Chocolate'))),
    ('soy milk|soya milk','green','cream',g('translate(20 29) scale(.38)',badge('Beans'))),
    ('oat milk','toast','cream',g('translate(20 29) scale(.38)',badge('Rice'))),
    ('almond milk','nut','cream',e('toast',32,41,6,8)+l('sand',2,'M32 35V46'))]:
    add(names,*bottle(c,d,art))
for key in ('Lemon Lime Orange Grapefruit Coconut Cucumber Mint Basil Ginger Strawberry Kiwi Watermelon '
            'Pineapple Mango Peach Raspberry Apple Blueberries Cherry Pomegranate Guava Grape Lychee '
            'DragonFruit Cranberry PassionFruit Pear Fig Honeydew Tangerine BloodOrange Plum Blackberry '
            'GreenApple StarFruit Papaya Apricot Yuzu Pomelo SweetLime Carrot Beetroot Spinach Celery '
            'Turmeric Tamarind Amla RedCurrant Gooseberry Mulberry Acai GreenGrapes Cantaloupe Jackfruit '
            'Clementine Mandarin').split():
    food={'Cherry':'Cherries','Grape':'Grapes'}.get(key,key)
    word = re.sub(r'(?<!^)([A-Z])',r' \1',key).lower().replace('blueberries','blueberry')
    art=badge(food)
    liquid = ('coral' if key in 'Strawberry Watermelon Raspberry Cherry Pomegranate Cranberry Beetroot RedCurrant'.split()
              else 'mint' if key in 'Lime Cucumber Mint Basil Kiwi GreenApple Celery Spinach GreenGrapes'.split()
              else 'lilac' if key in 'Blueberries Blackberry Mulberry Acai Grape Plum Fig'.split()
              else 'cream' if key in ['Coconut','Lychee'] else 'gold')
    extra = {'coconut':'|nariyal pani|tender coconut water','lemon':'|nimbu pani','lime':'|limewater'}.get(word,'')
    add(word+' water'+extra,*bottle(liquid,'sky',g('translate(17 26) scale(.47)',art)))
    add(word+' juice',l('pine',4,'M35 31L41 7H54'),p('lake','M9 15H53L48 55Q47 61 40 61H22Q15 61 14 55Z'),
        p('ice','M12 18H50L45 55H17Z'),p(liquid,'M14 27Q24 21 33 26Q41 30 48 26L45 55Q44 58 38 58H24Q18 58 17 54Z'),
        g('translate(26 26) scale(.57)',art),l('white',2,'M19 29L20 40'))
for names,c,d in [('tea|black tea','red','nut'),('chai|masala chai','orange','toast'),('green tea','teal','pear'),
                  ('matcha','pine','green'),('espresso','plum','nut'),('latte','lake','sand'),('cappuccino','nut','cream'),
                  ('hot chocolate|cocoa','berry','nut'),('herbal tea','green','gold'),('milk tea','grape','sand')]:
    add(names,l(c,6,'M42 26Q65 22 57 39L43 44'),p(c,'M6 23H48V38Q46 56 27 56Q7 56 6 38'),
        e('white',27,23,21,7),e(d,27,23,18,5),l('ice',3,'M21 13Q16 8 21 4M32 13Q27 8 32 4'),l('cream',3,'M13 33L16 42'))
for names,c,d in [('soda|soft drink','blue','sky'),('cola|coke','red','berry'),('energy drink','plum','lime'),
                  ('iced tea','orange','gold'),('lemonade','gold','lime'),('ginger ale','pine','gold')]:
    add(names,r('sky',17,4,30,56,4),r(c,13,9,38,46,6),e(d,32,32,15),
        p('white','M16 36Q28 21 47 30Q38 28 16 43'),l('white',3,'M20 16H30'))

group = 'Pantry'
for names,c,d in [('ketchup|tomato sauce','red','coral'),('mustard','gold','sun'),('mayo|mayonnaise','blue','cream'),
                  ('honey','orange','gold'),('pickles|pickle|achar','pine','pear'),('jam','berry','red'),
                  ('peanut butter','nut','sand'),('ghee','gold','cream'),('salsa','green','red'),('sauce|soy sauce','red','nut')]:
    add(names,r(c,13,6,38,10,3),r('sky',9,16,46,44,10),r(d,12,19,40,38,8),r('cream',11,27,42,21,3),
        e(c,32,37,8),l('white',3,'M17 21H23'))
for names,c,d in [('quinoa','sand','nut'),('oats|oatmeal','cream','sand'),('lentil|dal','sun','orange'),
                  ('chickpea|chana','gold','sand'),('rajma|kidney beans','red','berry'),('black beans','plum','ink'),
                  ('paneer','white','cream'),('curd|dahi','ice','white')]:
    add(names,e('lake',32,33,28,24),e('blue',32,33,26,21),e(c,32,30,25,19),ring(d,9,13,4,4),e(d,32,31,5))

def emit(path, data):
    if '--check' in sys.argv:
        if not path.exists() or path.read_text() != data:
            sys.exit(f'Out of date: {path}')
    else:
        path.parent.mkdir(exist_ok=True, parents=True)
        path.write_text(data)

assert len(set(drawings.values())) == len(drawings)
for name,body in drawings.items():
    key = 'Icon'+name
    folder = catalog / (key+'.imageset')
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 64 64">\n  {body}\n</svg>\n'
    ElementTree.fromstring(svg)
    assert all(re.fullmatch('[0-9A-Fa-f]{6}', color) for color in re.findall('#([^"]+)',svg)), name
    meta = {'images':[{'filename':key+'.svg','idiom':'universal'}],
            'info':{'author':'xcode','version':1},
            'properties':{'preserves-vector-representation':True,'template-rendering-intent':'original'}}
    emit(folder/(key+'.svg'), svg)
    emit(folder/'Contents.json',json.dumps(meta,indent=2)+'\n')

swift = ['// Generated by artwork/groceries.py. Edit the illustrations and aliases there.',
         'import SwiftUI', '', 'enum GroceryArtwork {',
         '    static let maxWords = '+str(max(len(key.split()) for key in aliases)),
         '    static func image(_ key: String) -> ImageResource? {', '        switch key {']
for name in drawings:
    cases = ', '.join(json.dumps(key) for key,value in aliases.items() if value==name)
    swift.append(f'        case {cases}: .icon{name}')
swift.extend(['        default: nil','        }','    }',
              '    // Fruit and vegetable artwork offered as profile avatars. Keys are stable once saved.'])
for group, field in (('Fruit', 'avatarFruit'), ('Vegetable', 'avatarVegetables')):
    swift.append(f'    static let {field}: [(key: String, label: String, image: ImageResource)] = [')
    for name in groups[group]:
        label = next(key for key,value in aliases.items() if value==name)
        swift.append(f'        ("{name}", "{label[0].upper()+label[1:]}", .icon{name}),')
    swift.append('    ]')
swift.extend(['#if IPHONE_PREVIEW',
              '    static let samples: [[String]] = ['])
for names in groups.values():
    swift.append('        [')
    for name in names:
        swift.append('            "'+next(key for key,value in aliases.items() if value==name)+'",')
    swift.append('        ],')
swift.extend(['    ]','#endif','}'])
emit(app/'Views/GroceryArtwork.swift','\n'.join(swift)+'\n')
print({key:len(names) for key,names in groups.items()},len(drawings),'SVGs')
gallery = [(group, name, [key for key, value in aliases.items() if value == name])
           for group, names in groups.items() for name in names]
emit(Path(__file__).with_name('grocery-gallery.js'),
     '// Generated by groceries.py\nconst icons = [\n'+',\n'.join(json.dumps(row) for row in gallery)+'\n];\n')
