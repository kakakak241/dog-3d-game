"""Local webcam and microphone bridge. No recording or remote uploads."""
import argparse, json, math, socket, time
from pathlib import Path
import cv2
import mediapipe as mp
import numpy as np

def pose(matrix):
    u,_,vh=np.linalg.svd(np.asarray(matrix)[:3,:3])
    r=u@vh
    if np.linalg.det(r)<0:
        u[:,-1]*=-1
        r=u@vh
    return np.array([math.degrees(math.atan2(r[2,1],r[2,2])),
                     math.degrees(math.atan2(-r[2,0],math.hypot(r[2,1],r[2,2]))),
                     math.degrees(math.atan2(r[1,0],r[0,0]))])

def mouth_feature(frame, landmarks, jaw):
    h,w=frame.shape[:2]
    points=np.array([(p.x*w,p.y*h) for p in landmarks],np.float32)
    a,b=points[61],points[291]
    if np.linalg.norm(b-a)<12: return None
    up=points[13]; down=points[14]
    mid=(a+b)/2
    axis=(b-a)/np.linalg.norm(b-a)
    vertical=np.array([-axis[1],axis[0]],np.float32)
    if np.dot(down-up,vertical)<0: vertical=-vertical
    width=np.linalg.norm(b-a)
    src=np.float32([mid-axis*width*.5-vertical*width*.3,mid+axis*width*.5-vertical*width*.3,mid-axis*width*.5+vertical*width*.8])
    dst=np.float32([[0,0],[63,0],[0,69]])
    crop=cv2.warpAffine(frame,cv2.getAffineTransform(src,dst),(64,70))
    hsv=cv2.cvtColor(crop,cv2.COLOR_BGR2HSV).astype(np.float32)/np.array([179,255,255])
    features=[]
    for y0,y1 in [(20,35),(35,50),(50,65)]:
        region=hsv[y0:y1,16:48]
        pink=((region[:,:,0]<.10)|(region[:,:,0]>.85))&(region[:,:,1]>.25)&(region[:,:,2]>.23)
        features.extend([pink.mean(),region[:,:,1].mean(),region[:,:,2].mean()])
    return np.array(features+[jaw*.5],dtype=np.float32)

class Mic:
    def __init__(self, threshold):
        self.threshold=threshold
        self.id=0
        self.level=0.
        self.last=0.
        self.loud=False
        self.status='off'
        self.stream=None
        try:
            import sounddevice as sd
            self.stream=sd.InputStream(channels=1,samplerate=16000,blocksize=800,callback=self.callback)
            self.stream.start()
            self.status='gate'
        except Exception as e:
            print('Microphone unavailable:',e,flush=True)
    def callback(self, data, frames, timing, status):
        self.level=float(np.sqrt(np.mean(data**2)))
        now=time.monotonic()
        if self.level>self.threshold and not self.loud and now-self.last>.9:
            self.id+=1
            self.last=now
            self.loud=True
        if self.level<self.threshold*.55:
            self.loud=False
    def close(self):
        if self.stream is not None:
            self.stream.close()

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('--camera',type=int,default=0)
    ap.add_argument('--mic-threshold',type=float,default=.075)
    ap.add_argument('--no-mic',action='store_true')
    args=ap.parse_args()
    model=Path(__file__).with_name('face_landmarker.task')
    options=mp.tasks.vision.FaceLandmarkerOptions(
        base_options=mp.tasks.BaseOptions(model_asset_path=str(model)),
        running_mode=mp.tasks.vision.RunningMode.VIDEO,
        num_faces=1,output_face_blendshapes=True,
        output_facial_transformation_matrixes=True)
    cap=cv2.VideoCapture(args.camera)
    if not cap.isOpened(): raise RuntimeError('Camera unavailable; check index and permissions')
    cap.set(cv2.CAP_PROP_FRAME_WIDTH,640)
    cap.set(cv2.CAP_PROP_FRAME_HEIGHT,480)
    mic=None if args.no_mic else Mic(args.mic_threshold)
    sock=socket.socket(socket.AF_INET,socket.SOCK_DGRAM)
    neutral=None; samples={}; collecting=None; batch=[]; tongue=False; last_ms=-1
    try:
        with mp.tasks.vision.FaceLandmarker.create_from_options(options) as detector:
            while True:
                ok,frame=cap.read()
                if not ok: break
                ts=max(last_ms+1,int(time.monotonic()*1000)); last_ms=ts
                rgb=cv2.cvtColor(frame,cv2.COLOR_BGR2RGB)
                result=detector.detect_for_video(mp.Image(image_format=mp.ImageFormat.SRGB,data=rgb),ts)
                valid=bool(result.face_landmarks and result.facial_transformation_matrixes)
                data={'v':1,'face':valid,'tongue':False,'jaw':0.,'bark_id':mic.id if mic else 0,'mic':mic.status if mic else 'off'}
                current=None; feature=None; jaw=0.
                if valid:
                    current=pose(result.facial_transformation_matrixes[0])
                    if neutral is None: neutral=current.copy()
                    delta=(current-neutral+180)%360-180
                    scores={x.category_name:x.score for x in result.face_blendshapes[0]}
                    jaw=float(scores.get('jawOpen',0))
                    feature=mouth_feature(frame,result.face_landmarks[0],jaw)
                    if collecting is not None and feature is not None and jaw>.10:
                        batch.append(feature)
                        if len(batch)>=24:
                            samples[collecting]=np.mean(batch,axis=0)
                            collecting=None; batch=[]
                    if len(samples)==2 and feature is not None and jaw>.12:
                        separation=np.linalg.norm(samples[1]-samples[2])
                        d1=np.linalg.norm(feature-samples[1]); d2=np.linalg.norm(feature-samples[2])
                        tongue=bool(separation>.045 and d2<d1*(1.02 if tongue else .82) and d2<separation*1.7)
                    else: tongue=False
                    data.update(pitch=float(delta[0]),yaw=float(-delta[1]),roll=float(-delta[2]),jaw=jaw,tongue=tongue)
                else: tongue=False
                sock.sendto(json.dumps(data).encode(),('127.0.0.1',17665))
                preview=cv2.flip(frame,1)
                for i,line in enumerate(['C: neutral | 1: open mouth, tongue IN | 2: tongue OUT','Hold expression for 24 frames; Esc closes tracker',
                    f'Face: {valid} | tongue: {tongue} | jaw: {jaw:.2f} | calibrated: {len(samples)}/2',
                    f'Collecting: {collecting} {len(batch)}/24 | mic RMS: {mic.level if mic else 0:.3f}']):
                    cv2.putText(preview,line,(8,22+i*22),cv2.FONT_HERSHEY_SIMPLEX,.46,(255,255,255),1,cv2.LINE_AA)
                cv2.imshow('Dog tracker - calibration',preview)
                key=cv2.waitKey(1)&255
                if key==27: break
                if key==ord('c') and current is not None: neutral=current.copy()
                if key in (ord('1'),ord('2')):
                    collecting=int(chr(key)); batch=[]
                if cv2.getWindowProperty('Dog tracker - calibration',cv2.WND_PROP_VISIBLE)<1: break
    finally:
        cap.release(); cv2.destroyAllWindows(); sock.close()
        if mic: mic.close()

if __name__=='__main__': main()
