from pathlib import Path
Path("dist").mkdir(exist_ok=True)
root=Path("epublibre.koplugin")
s="""-- ePubLibre 0.8.1 single-file update for 0.6.1. Drop into ui/app.lua.
local overrides={}
"""
for name in ['config/options','config/library','core/validate','services/releases','services/maintenance','services/health','services/background','services/transfers','ui/download','ui/app']:
 s+='\n-- '+name+'\noverrides["'+name+'"]=function()\n'+(root/(name+'.lua')).read_text()+'\nend\n'
s+="""
return function(original,root)
    local function load(name)
        if overrides[name] then return overrides[name]() end
        return original(name)
    end
    return load("ui/app")(load,root)
end
"""
Path('dist/app.lua').write_text(s)
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED
from hashlib import sha256
out=Path("dist/epl-update.zip")
assert len(s.encode())<=262144
with ZipFile(out,"w") as z:
    z.writestr(ZipInfo("app.lua"),s.encode(),compress_type=ZIP_DEFLATED)
assert out.stat().st_size<=524288
out.with_suffix(".zip.sha256").write_text(sha256(out.read_bytes()).hexdigest()+"  epl-update.zip\n")
