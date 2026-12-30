# SPDX-License-Identifier: AGPL-3.0-only
"""Builds the two data files `ChineseG2P` reads. See README.md.

usage: generate.py <folder with train/dev .sent/.lb from g2pM> <Unihan_Readings.txt> <output folder>
"""
import collections,json,os,re,sys
import numpy as np
import pypinyin
from misaki.tone_sandhi import ToneSandhi
from pypinyin import lazy_pinyin,Style
from pypinyin.contrib.tone_convert import to_tone3
from misaki.zh import ZHG2P
from g2pM import G2pM
data,unihan,out=sys.argv[1:4]
t3=lambda p: to_tone3(p,neutral_tone_with_five=True).replace('ü','v')
chars={}
for line in open(unihan):
    f=line.rstrip('\n').split('\t')
    if len(f)==3 and f[1]=='kMandarin':
        c=int(f[0][2:],16)
        if 0x4e00<=c<=0x9fff or 0x3400<=c<=0x4dbf or c==0x3007:
            x=t3(f[2].split()[0])
            if re.fullmatch(r'[a-zê]+[1-5]',x): chars[chr(c)]=x
chars.setdefault('〇','ling2')
# Words whose second syllable is unstressed. The list is PaddleSpeech's, without
# the ones that standard dictionaries read with a full tone.
full={'大人','大意','地道','分析','幸福','计划','介绍','逻辑','报复','刺激','费用','不由','下水','一辈','两口','世故','冷战','利害','合同'}
unstressed=sorted(w for w in ToneSandhi().must_neural_tone_words-full if re.fullmatch('[\u4e00-\u9fff]{2,}',w))
# Everyday words that must never depend on the network. Written for this project.
words='''银行 yin2 hang2,央行 yang1 hang2,行业 hang2 ye4,行长 hang2 zhang3,行列 hang2 lie4,行为 xing2 wei2,行动 xing2 dong4,
因为 yin1 wei4,为了 wei4 le5,为什么 wei4 shen2 me5,认为 ren4 wei2,以为 yi3 wei2,成为 cheng2 wei2,作为 zuo4 wei2,称为 cheng1 wei2,
首都 shou3 du1,都市 du1 shi4,成都 cheng2 du1,音乐 yin1 yue4,快乐 kuai4 le4,重庆 chong2 qing4,重新 chong2 xin1,重复 chong2 fu4,重要 zhong4 yao4,
觉得 jue2 de5,觉悟 jue2 wu4,睡觉 shui4 jiao4,睡着 shui4 zhao2,着急 zhao2 ji2,沿着 yan2 zhe5,随着 sui2 zhe5,
长大 zhang3 da4,校长 xiao4 zhang3,家长 jia1 zhang3,部长 bu4 zhang3,市长 shi4 zhang3,队长 dui4 zhang3,成长 cheng2 zhang3,长城 chang2 cheng2,长期 chang2 qi1,
理发 li3 fa4,白发 bai2 fa4,发现 fa1 xian4,高兴 gao1 xing4,兴趣 xing4 qu4,兴奋 xing1 fen4,方便 fang1 bian4,随便 sui2 bian4,
教室 jiao4 shi4,教师 jiao4 shi1,教书 jiao1 shu1,干净 gan1 jing4,干部 gan4 bu4,答应 da1 ying5,应该 ying1 gai1,反应 fan3 ying4,适应 shi4 ying4,
部分 bu4 fen5,过分 guo4 fen4,充分 chong1 fen4,中毒 zhong4 du2,中国 zhong1 guo2,数学 shu4 xue2,数字 shu4 zi4,角色 jue2 se4,
当作 dang4 zuo4,上当 shang4 dang4,适当 shi4 dang4,当时 dang1 shi2,当然 dang1 ran2,空气 kong1 qi4,空白 kong4 bai2,
目的 mu4 di4,的确 di2 que4,了解 liao3 jie3,除了 chu2 le5,还是 hai2 shi4,还有 hai2 you3,还原 huan2 yuan2,还钱 huan2 qian2,还给 huan2 gei3,还债 huan2 zhai4,还清 huan2 qing1,还书 huan2 shu1,偿还 chang2 huan2,归还 gui1 huan2,
差别 cha1 bie2,差不多 cha4 bu5 duo1,出差 chu1 chai1,好奇 hao4 qi2,爱好 ai4 hao4,几乎 ji1 hu1,尽管 jin3 guan3,尽力 jin4 li4,
弹琴 tan2 qin2,子弹 zi3 dan4,背包 bei1 bao1,背后 bei4 hou4,似乎 si4 hu1,似的 shi4 de5,调查 diao4 cha2,调整 tiao2 zheng3,
传统 chuan2 tong3,传记 zhuan4 ji4,处理 chu3 li3,到处 dao4 chu4,好处 hao3 chu4,假期 jia4 qi1,相信 xiang1 xin4,相片 xiang4 pian4,
会计 kuai4 ji4,开会 kai1 hui4,血液 xue4 ye4,模样 mu2 yang4,模式 mo2 shi4,正月 zheng1 yue4,正在 zheng4 zai4,供应 gong1 ying4,
只有 zhi3 you3,只是 zhi3 shi4,一只 yi1 zhi1,曾经 ceng2 jing1,更加 geng4 jia1,五更 wu3 geng1,倒是 dao4 shi4,倒霉 dao3 mei2,地方 di4 fang5,地球 di4 qiu2,
结果 jie2 guo3,结实 jie1 shi5,不得不 bu4 de2 bu4,不得了 bu4 de2 liao3,了不起 liao3 bu5 qi3,受不了 shou4 bu5 liao3,便是 bian4 shi4,参加 can1 jia1,人参 ren2 shen1'''
words=[w.split() for w in words.replace('\n','').split(',')]
assert all(len(w[0])==len(w)-1 for w in words),[w for w in words if len(w[0])!=len(w)-1]
m=G2pM(); cls=[m.idx2class[i].replace('u:','v') for i in range(len(m.idx2class))]
tr=collections.defaultdict(set)
for f in ('train','dev'):
    for s,y in zip(open(f'{data}/{f}.sent'),open(f'{data}/{f}.lb')): tr[s[s.index('\u2581')+1]].add(y.strip().replace('u:','v'))
# characters the corpus only ever hears one way
for c,v in tr.items():
    if len(v)==1 and c in chars: chars[c]=next(iter(v))
poly={c:v for c,v in tr.items() if len(v)>1 and c in m.char2idx}
# pypinyin's phrases (MIT): those the characters alone would misread, or with a
# character of several readings. The words above win.
own={w[0]:w[1:] for w in words}
for w in json.load(open(os.path.join(os.path.dirname(pypinyin.__file__),'phrases_dict.json'))):
    if w in own or not re.fullmatch('[\u4e00-\u9fff]{2,}',w): continue
    x=[t3(p) for p in lazy_pinyin(w,style=Style.TONE)]
    if len(x)==len(w) and any(c in poly or chars.get(c)!=p for c,p in zip(w,x)): own[w]=x
syl=set(chars.values())|{p for x in own.values() for p in x}|set(cls)|{chars_t for v in poly.values() for chars_t in v}
base=sorted({s[:-1] for s in syl}); tab={}
def tmpl(b):
    # tone placeholder kept as "0"
    p=ZHG2P.py2ipa(b.replace('v','ü')+'1')
    q=ZHG2P.py2ipa(b.replace('v','ü')+'5')
    i=p.index('→'); r=(p[:i]+'0'+p[i+1:]).replace(chr(815),''); assert r.replace('0','')==q.replace(chr(815),''),(b,r,q); return r
bad=[]
for b in base:
    try: tab[b]=tmpl(b)
    except Exception as e: bad.append((b,str(e)[:60]))
print('syllables',len(tab),'bad',bad[:40]); ok=lambda p:p[:-1] in tab
chars={c:p for c,p in chars.items() if ok(p)}
by=collections.defaultdict(list)
for c,p in chars.items(): by[p].append(c)
L=['# syllable']+[f'{b} {r}' for b,r in tab.items()]
L+=['# characters']+[f'{p} {"".join(sorted(c))}' for p,c in sorted(by.items())]
L+=['# polyphones']+[f'{c} {" ".join(sorted(p for p in v if ok(p)))}' for c,v in sorted(poly.items())]
L+=['# words']+[f'{w} {" ".join(x)}' for w,x in sorted(own.items()) if all(map(ok,x))]
L+=['# unstressed',' '.join(unstressed)]
L+=['# network characters']+[' '.join('\ufffd' if c.isspace() else c for c,i in sorted(m.char2idx.items(),key=lambda x:x[1]) if len(c)==1 and i>3)]
# indices must be contiguous: check
ids=[i for c,i in sorted(m.char2idx.items(),key=lambda x:x[1])]; assert ids==list(range(len(ids)))
multi=[c for c in m.char2idx if len(c)!=1]; print('multi tokens',multi[:10],len(m.char2idx))
L+=['# network classes',' '.join(cls)]
open(out+'/ChinesePinyin.txt','w').write('\n'.join(L)+'\n')
W=[m.embeddings,m.weight_ih,m.weight_hh,m.bias_ih,m.bias_hh,m.weight_ih_reverse,m.weight_hh_reverse,m.bias_ih_reverse,m.bias_hh_reverse,m.hidden_weight_l0,m.hidden_bias_l0,m.hidden_weight_l1,m.hidden_bias_l1]
print([w.shape for w in W],max(abs(w).max() for w in W))
b=b''.join(np.asarray(w,dtype='<f2').tobytes() for w in W); open(out+'/ChinesePolyphones.bin','wb').write(b)
print(len(chars),len(unstressed),len(poly),len(b))
