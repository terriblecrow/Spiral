"""Build the local Dreamcast disc index from LaunchBox Metadata.zip. No artwork downloaded."""
import collections, json, pathlib, re, sys, zipfile
import xml.etree.ElementTree as ET

with zipfile.ZipFile(sys.argv[1]) as source:
    data=source.read("Metadata.xml")

def records(tag,needle):
    for m in re.finditer(b"<"+tag+b">.*?</"+tag+b">",data,re.S):
        if needle in m[0]:
            yield {a.tag:a.text for a in ET.fromstring(m[0])}

games={g["DatabaseID"]:g["Name"] for g in records(b"Game",b"<Platform>Sega Dreamcast</Platform>")}
aliases=collections.defaultdict(set)
for a in records(b"GameAlternateName",b"<AlternateName>"):
    if a["DatabaseID"] in games and a["AlternateName"]:
        aliases[a["DatabaseID"]].add(a["AlternateName"])

regions={"North America":"USA","United States":"USA","Europe":"Europa","Japan":"Japón",
         "United Kingdom":"Reino Unido","Germany":"Alemania","France":"Francia",
         "Spain":"España","Brazil":"Brasil","Italy":"Italia","World":"Mundial"}
items=[]
for x in records(b"GameImage",b"<Type>Disc</Type>"):
    i=x["DatabaseID"]
    if i not in games: continue
    f=x["FileName"]
    assert re.fullmatch(r"(?:r[0-9]+_)?[a-f0-9-]{36}\.(png|jpg)",f)
    region=x.get("Region") or "Sin región"
    items.append(dict(title=games[i],region=regions.get(region,region),file=f,aliases=sorted(aliases[i])))
items.sort(key=lambda a:(a["title"].casefold(),a["region"]!="USA",a["region"],a["file"]))
def group(x):return (x["title"],x["region"])
totals=collections.Counter(map(group,items))
numbers=collections.Counter()
for x in items:
    g=group(x)
    numbers[g]+=1
    x["variant"]=(f" · Variante {numbers[g]} de {totals[g]}" if totals[g]>1 else "")
assert len(items)==len(set(x["file"] for x in items))>500
print(len(items),"imágenes,",len(set(x["title"] for x in items)),"títulos")
pathlib.Path(__file__).with_name("DiscArt.json").write_text(json.dumps(items,ensure_ascii=False,separators=(',',':')),encoding="utf-8")

