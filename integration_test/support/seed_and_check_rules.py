"""Fill the local Firebase emulators with demo data and check firestore.rules.

Talks only to 127.0.0.1 (emulators:start --only auth,firestore). Exits with an
error if any rule behaves differently from what is expected.
"""
import datetime as dt
import json
import sys
import urllib.error
import urllib.request

PR='roofinity-9735d'
def rq(url,body=None,method=None,tok='owner'):
    r=urllib.request.Request(url,data=json.dumps(body).encode() if body is not None else None,method=method,headers={'Content-Type':'application/json',**({'Authorization':'Bearer '+tok} if tok else {})})
    try:
        with urllib.request.urlopen(r) as f: return f.status,json.load(f)
    except urllib.error.HTTPError as e: return e.code,json.loads(e.read() or b'{}')
A='http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:'
F=f'http://127.0.0.1:8080/v1/projects/{PR}/databases/(default)/documents/'
def v(x):
    if isinstance(x,bool): return {'booleanValue':x}
    if isinstance(x,int): return {'integerValue':str(x)}
    if isinstance(x,float): return {'doubleValue':x}
    if isinstance(x,str): return {'stringValue':x}
    if x is None: return {'nullValue':None}
    if isinstance(x,list): return {'arrayValue':{'values':[v(i) for i in x]}}
    if isinstance(x,dt.datetime): return {'timestampValue':x.strftime('%Y-%m-%dT%H:%M:%SZ')}
    return {'mapValue':{'fields':{k:v(i) for k,i in x.items()}}}
def put(path,d,tok='owner',mask=None):
    u=F+path
    if mask: u+='?'+'&'.join('updateMask.fieldPaths='+m for m in mask)
    return rq(u,{'fields':{k:v(i) for k,i in d.items()}},'PATCH',tok)
def user(email):
    s,r=rq(A+'signUp?key=x',{'email':email,'password':'demo1234','returnSecureToken':True},tok=None)
    if s!=200: s,r=rq(A+'signInWithPassword?key=x',{'email':email,'password':'demo1234','returnSecureToken':True},tok=None)
    return r['localId'],r['idToken']
now=dt.datetime.now(dt.timezone.utc)
b,bt=user('buyer@demo.test');s,st=user('agent@demo.test');a,at=user('admin@roofinity.com');o,ot=user('other@demo.test')
put(f'users/{b}',dict(uid=b,name='Demo Buyer',email='buyer@demo.test',role='Buyer',akraId=None,favorites=['ad1','ad3']))
put(f'users/{s}',dict(uid=s,name='Demo Agent',email='agent@demo.test',role='Seller',akraId='100200'))
put(f'users/{a}',dict(uid=a,name='Roofinity Admin',email='admin@roofinity.com',role='Admin'))
put(f'users/{o}',dict(uid=o,name='Other Buyer',email='other@demo.test',role='Buyer',akraId=None))
I=lambda i:f'https://images.unsplash.com/photo-{i}?w=1000&q=80&fm=jpg'
g={'1512917774080-9991f1c4c750':.0100,'1600596542815-ffad4c1539a9':.0297,'1564013799919-ab600027ffc6':.0827,'1600585154340-be6161a56a0c':.1195,'1522708323590-d24dbb6b0267':.1984,'1560448204-e02f11c3d0e2':.2054,'1493809842364-78817add7ffb':.2808,'1600607687939-ce8a6c25118c':.3016,'1580587771525-78b9dba3b914':.4263}
def ad(i,t,p,d,ids,st_):
    sc=[g[x] for x in ids]
    put('ads/'+i,dict(sellerId=s,sellerName='Demo Agent',title=t,price=p,description=d,imageUrls=[I(x) for x in ids],paymentSlipUrl='http://10.0.2.2:8000/slip.png',paymentStatus=st_,aiVerified=True,aiCheck=dict(verdict='authentic',maxFakeScore=max(sc),fakeScores=sc,threshold=0.5980272889137268,modelVersion='efficientnet_b0-v1',checkedAt=now),createdAt=now))
k=list(g)
ad('ad1','Modern Villa with Pool, DHA Phase 8','85000000','Five-bedroom villa with a private pool, large lawn and covered parking for three cars. Close to the main boulevard and parks.',[k[0],k[1],k[6]],'Approved')
ad('ad2','Family House, Bahria Town','42000000','Four-bedroom family house with a wide driveway, two lounges and a landscaped front garden in a gated community.',[k[2],k[3],k[7]],'Approved')
ad('ad3','Furnished Apartment, Clifton','31000000','Two-bedroom furnished apartment with natural light, modern kitchen and secure parking near the sea view.',[k[4],k[5],k[6]],'Approved')
for n in range(4,7): ad(f'ad{n}','Contemporary Home, Gulshan' if n==4 else f'Corner House, Block {n}',f'{n*6000000}','Well-kept home with bright rooms, modern fittings and easy access to schools and markets.',[k[n-1],k[0],k[n]],'Approved')
ad('ad9','Luxury Bungalow, PECHS','67000000','Elegant bungalow with six bedrooms, terrace and servant quarter on a quiet street.',[k[1],k[7],k[3]],'Pending')
c='_'.join(sorted([b,s]))
put('chats/'+c,dict(buyerId=b,buyerName='Demo Buyer',sellerId=s,sellerName='Demo Agent',participants=[b,s],lastMessage='Great, see you on Saturday at 4 pm.',lastMessageTime=now))
for n,(w,t) in enumerate([(b,'Hello, is the DHA Phase 8 villa still available?'),(s,'Yes, it is. Would you like to visit this week?'),(b,'Saturday afternoon works for me.'),(s,'Great, see you on Saturday at 4 pm.')]):
    put(f'chats/{c}/messages/m{n}',dict(senderId=w,text=t,timestamp=now-dt.timedelta(minutes=10-n)))
# rules checks
def q(tok,coll,field,val):
    return rq(F[:-1]+':runQuery',{'structuredQuery':{'from':[{'collectionId':coll}],'where':{'fieldFilter':{'field':{'fieldPath':field},'op':'EQUAL','value':v(val)}}}},tok=tok)[0]
get=lambda tok,p:rq(F+p,tok=tok)[0]
T=[('anon read ad',get(None,'ads/ad1'),403),('buyer read live',get(bt,'ads/ad1'),200),('buyer read pending',get(bt,'ads/ad9'),403),('agent own pending',get(st,'ads/ad9'),200),
('buyer q live',q(bt,'ads','paymentStatus','Approved'),200),('buyer q pending',q(bt,'ads','paymentStatus','Pending'),403),('admin q pending',q(at,'ads','paymentStatus','Pending'),200),('agent q own',q(st,'ads','sellerId',s),200),
('agent self-approve',put('ads/ad9',dict(paymentStatus='Approved'),st,['paymentStatus'])[0],403),('admin approve',put('ads/ad9',dict(paymentStatus='Approved'),at,['paymentStatus'])[0],200),('admin back',put('ads/ad9',dict(paymentStatus='Pending'),at,['paymentStatus'])[0],200),
('buyer->Admin',put(f'users/{b}',dict(role='Admin'),bt,['role'])[0],403),('buyer favs',put(f'users/{b}',dict(favorites=['ad1','ad3']),bt,['favorites'])[0],200),
('edit other user',put(f'users/{s}',dict(name='x'),bt,['name'])[0],403),('buyer posts ad',put('ads/zz',dict(sellerId=b,paymentStatus='Pending'),bt)[0],403),('agent posts approved',put('ads/zz',dict(sellerId=s,paymentStatus='Approved'),st)[0],403),
('outsider reads chat',get(ot,'chats/'+c),403),('outsider reads msgs',get(ot,f'chats/{c}/messages/m0'),403),('outsider writes msg',put(f'chats/{c}/messages/z',dict(senderId=o,text='x'),ot)[0],403),('participant msgs',get(bt,f'chats/{c}/messages/m0'),200),
('agent posts pending',put('ads/zz',dict(sellerId=s,paymentStatus='Pending'),st)[0],200)]
rq(F+'ads/zz',method='DELETE')
for n,x,e in T: print('ok ' if x==e else 'FAIL',n,x,e)
print(f'{sum(x == e for _, x, e in T)}/{len(T)} rule checks passed')
sys.exit(any(x != e for _, x, e in T))
