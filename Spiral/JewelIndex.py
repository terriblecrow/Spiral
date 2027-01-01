"""Build the local Dreamcast jewel case index from LaunchBox Metadata.zip. No artwork downloaded."""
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
pairs=collections.defaultdict(lambda:collections.defaultdict(list))
for x in records(b"GameImage",b"<Type>Box - "):
    i=x["DatabaseID"]
    if i not in games or x["Type"] not in ("Box - Front","Box - Back","Box - Spine"): continue
    f=x["FileName"]
    assert re.fullmatch(r"(?:r[0-9]+_)?[a-f0-9-]{36}\.(png|jpg)",f),f
    region=x.get("Region") or "Sin región"
    key=(i,regions.get(region,region))
    pairs[key][x["Type"][6:].lower()].append(f)
items=[]
for (i,region),faces in pairs.items():
    if faces["front"] and faces["back"]:
        items.append(dict(title=games[i],region=region,aliases=sorted(aliases[i]),**faces))
items.sort(key=lambda a:(a["title"].casefold(),a["region"]!="USA",a["region"]))
print(len(items),"pares",len(set(x["title"] for x in items)),"títulos",sum("spine" in x for x in items),"lomos")
pathlib.Path(__file__).with_name("Jewel.json").write_text(json.dumps(items,ensure_ascii=False,separators=(',',':')),encoding="utf-8")
