"""Fit existing four-bone weights to reduce edge strain across Godot poses.
Run python godot_tools/fit_skin.py BASE ARMS OUTPUT. BASE contains original
GLBs and --skin-dump JSONL, ARMS contains matching --arm-check dumps.
"""
from check_skin import mesh
from pathlib import Path
import numpy as np
import json, sys
from concurrent.futures import ProcessPoolExecutor

def fit(path):
    data,x,w,j,names,a,b = mesh(path)
    # Share one fit across UV seams. Keep each original bone palette intact.
    _,ix,inv = np.unique(x, axis=0, return_index=True,return_inverse=True)
    inv = inv.ravel()
    assert np.array_equal(j[ix][inv],j) and np.allclose(w[ix][inv],w)
    x,joint,orig = x[ix],j[ix],w[ix]
    a,b = np.unique(np.sort(np.stack([inv[a],inv[b]],1),1),axis=0).T
    d = np.linalg.norm(x[a]-x[b],axis=1)
    region = (x[:,1]>.32)&(x[:,1]<1.62)
    use = (region[a]|region[b]) & (d>.001) & ((orig[a,0]<.99999)|(orig[b,0]<.99999))
    a,b,d = a[use],b[use],d[use]
    verts,edges = np.unique(np.stack([a,b]),return_inverse=True)
    a,b = edges.reshape(2,-1)
    lines = path.with_suffix('.jsonl').read_text().splitlines()
    arms = (Path(sys.argv[2])/path.with_suffix('.jsonl').name).read_text().splitlines()
    poses = [json.loads(l) for l in lines+arms]
    sample = [m for i,(c,t,m) in enumerate(poses) if i%6==0 or 'tornado' in c or c in ('W.armsUp','T.slam.a','M.axe')]
    mat = np.array([[m[n] for m in sample] for n in names],np.float32).reshape(len(names),-1,4,3)
    pos = np.column_stack([x[verts],np.ones(len(verts),np.float32)])
    rest = orig[verts]
    points = np.einsum('vi,vkpij->vkpj',pos,mat[joint[verts]])
    base = np.einsum('vk,vkpj->vpj',rest,points)
    delta = points-base[:,None]
    delta[rest==0]=0
    # Minimize strain outside a soft tolerance, regularizing against
    # displacement from the authored pose. Project back to the simplex.
    change = np.zeros_like(rest)
    momentum = change.copy()
    scale = np.maximum(.005,np.sqrt((delta**2).sum((1,3)).mean(1)))
    for step in range(48):
        offset = np.einsum('vk,vkpj->vpj',change,delta)
        diff = base+offset
        edge = diff[a]-diff[b]
        length = np.maximum(1e-7,np.sqrt(np.einsum('epj,epj->ep',edge,edge)))
        residual = length-np.clip(length,.75*d[:,None],1.34*d[:,None])
        edge *= (residual/length)[:,:,None]
        grad = offset*.08
        np.add.at(grad,a,edge)
        np.subtract.at(grad,b,edge)
        g = np.einsum('vpj,vkpj->vk',grad,delta)/len(sample)
        momentum = .78*momentum - .18*g/scale[:,None]**2
        trial = rest+change+momentum
        trial[rest==0]=-10
        ordered = np.sort(trial)[:,::-1]
        threshold = ((ordered.cumsum(1)-1)/np.arange(1,5,dtype=np.float32)).max(1)
        change = np.maximum(0,trial-threshold[:,None])-rest
        change[~region[verts]]=0
        change *= np.minimum(1,.16/np.maximum(1e-6,abs(change).max(1)))[:,None]
    orig[verts] += change
    w[:] = orig[inv]
    assert np.allclose(w.sum(1),1) and w.min()>=0
    (Path(sys.argv[3])/path.name).write_bytes(data)
    print(path.stem,len(verts),flush=True)

if __name__=='__main__':
    Path(sys.argv[3]).mkdir(exist_ok=True)
    with ProcessPoolExecutor(4) as pool:
        list(pool.map(fit,sorted(Path(sys.argv[1]).glob('*.glb'))))
