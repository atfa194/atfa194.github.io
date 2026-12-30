import torch,torch.nn as nn,torch.nn.functional as FF,numpy as np,cv2,json,sys,random,time
torch.set_num_threads(2)
class Net(nn.Module):
    def __init__(s,c=16):
        super().__init__()
        def cb(i,o,k=3,st=1,d=1): return nn.Sequential(nn.Conv2d(i,o,k,st,d*(k//2),dilation=d,bias=False),nn.BatchNorm2d(o),nn.ReLU())
        s.a=nn.Sequential(cb(3,c,3,2),cb(c,c)); s.b=nn.Sequential(cb(c,2*c,3,2),cb(2*c,2*c),cb(2*c,2*c))
        s.c=nn.Sequential(cb(2*c,4*c,3,2),cb(4*c,4*c),cb(4*c,4*c,3,1,2),cb(4*c,4*c,3,1,4),cb(4*c,4*c)); s.d=nn.Sequential(cb(6*c,3*c),cb(3*c,3*c),nn.Conv2d(3*c,1,1)); s.d[-1].bias.data.fill_(-4.6)
    def forward(s,x):
        x=(x-110)/60; b=s.b(s.a(x)); c=s.c(b); return s.d(torch.cat([b,FF.interpolate(c,scale_factor=2.0,mode='nearest')],1))
