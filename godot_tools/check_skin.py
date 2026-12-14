"""Measure linear skinning of exported GLBs with Godot --test-bones --skin-dump DIR.
Add --arm-check to the Godot command to include overhead arm width checks.
"""
import sys, json, struct
from pathlib import Path
import numpy as np

def mesh(path):
    data = bytearray(path.read_bytes())
    end = 20 + struct.unpack_from('<I', data, 12)[0]
    doc = json.loads(data[20:end])
    prim = doc['meshes'][0]['primitives'][0]
    def get(key):
        a = doc['accessors'][prim['indices'] if key == 'indices' else prim['attributes'][key]]
        v = doc['bufferViews'][a['bufferView']]
        dtype = {5126:'<f4',5125:'<u4',5123:'<u2',5121:'u1'}[a['componentType']]
        size = {'SCALAR':1,'VEC3':3,'VEC4':4}[a['type']]
        return np.frombuffer(data, dtype, size*a['count'],end+8+v.get('byteOffset',0)+a.get('byteOffset',0)).reshape(-1,size)
    x,w,j = map(get, ('POSITION','WEIGHTS_0','JOINTS_0'))
    names = [doc['nodes'][i]['name'] for i in doc['skins'][0]['joints']]
    assert 'neutral_bone' not in names, f'{path}: exporter added unweighted fallback vertices'
    assert np.allclose(w.sum(1),1) and np.all(w>=0) and j.max()<len(names)
    tri = get('indices').reshape(-1,3)
    a,b = np.unique(np.sort(np.stack([tri, np.roll(tri,1,1)],2).reshape(-1,2),1),axis=0).T
    return data,x,w,j,names,a,b

def check(path):
    data,x,w,j,names,a,b = mesh(path)
    def length(y):
        d = y[a]-y[b]
        return np.sqrt(np.einsum('ij,ij->i',d,d))
    d = length(x)
    a,b,d = (q[d>.003] for q in (a,b,d))
    y = np.column_stack([x,np.ones(len(x),np.float32)])
    parts = np.array(names)[j[np.arange(len(j)),w.argmax(1)]]
    bad = np.zeros(len(a),int)
    worst = 0
    widths = []
    lines = path.with_suffix('.jsonl').read_text().splitlines()
    assert lines
    for line in lines:
        clip,t,m = json.loads(line)
        mat = np.array([m[n] for n in names],np.float32).reshape(-1,4,3)
        p = sum(np.einsum('ij,ijk->ik',y,mat[j[:,i]]) * w[:,i,None] for i in range(4))
        if clip == 'W.armsUp' and t > 0:
            # Compare minor-axis spread in the same upper-arm slices, pulling
            # posed points back to the arm frame to remove rigid rotation.
            for sign,side in ((1,'ls'),(-1,'rs')):
                for cut in (.29,.31,.33,.35,.37):
                    mask = (abs(sign*x[:,0]-cut)<.012) & (x[:,1]>1.2)
                    if mask.sum() < 6:
                        continue
                    flat = p[mask] @ mat[names.index(side),:3].T
                    posed = np.linalg.eigvalsh(np.cov(flat[:,1:].T))[0]
                    rest = np.linalg.eigvalsh(np.cov(x[mask,1:].T))[0]
                    widths.append(np.sqrt(posed/rest))
        r = length(p)/d
        assert np.isfinite(r).all()
        bad += (r>1.75)|(r<.45)
        worst = max(worst,r.max())
    stats = {n:int(bad[parts[a]==n].sum()) for n in names}
    if widths:
        print(f'{path.stem} arm width min {min(widths):.3f} median {np.median(widths):.3f}')
    print(path.stem,len(names),len(lines),round(100*bad.mean()/len(lines),3),round(float(worst),2),sorted(stats.items(),key=lambda kv:-kv[1])[:6],flush=True)

if __name__=='__main__':
    for path in sorted(Path(sys.argv[1]).glob('*.glb')):
        check(path)
