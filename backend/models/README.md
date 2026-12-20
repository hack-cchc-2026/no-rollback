# Pesos

No se versionan. Desde `backend/`:

```bash
curl -L --fail -o models/buildvision-hazards-v0.3.pt \
  https://huggingface.co/constructelligence/construction-site-safety-hazards/resolve/main/buildvision-hazards-v0.3.pt
curl -L --fail -o models/killuminati-construction-ppe-v8s.pt \
  https://huggingface.co/killuminati1/construction-ppe-yolov8/resolve/main/best.pt
curl -L --fail -o models/yolo26n-pose.pt \
  https://github.com/ultralytics/assets/releases/download/v8.4.0/yolo26n-pose.pt
```

Un `.pt` puede ejecutar código al cargarse: usar solo estos orígenes. Revisar sus licencias antes de distribuir.
