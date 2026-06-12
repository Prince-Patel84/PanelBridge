import time
import requests
import cv2
from PIL import Image
import io
import os
import glob
import logging
from logging.handlers import RotatingFileHandler

SERVER = "https://thesis-exchanges-subscriber-framework.trycloudflare.com/"
LOG_FILE = "client.log"

# Setup rotating logs
logger = logging.getLogger("VideoCaptureClient")
logger.setLevel(logging.INFO)
handler = RotatingFileHandler(LOG_FILE, maxBytes=1024, backupCount=3)
formatter = logging.Formatter('%(asctime)s %(levelname)s: %(message)s')
handler.setFormatter(formatter)
logger.addHandler(handler)

current_device = None
cap = None
is_online = False

def find_capture_device(min_width=640, min_height=480):
    # Skip internal webcams
    devices = sorted(glob.glob("/dev/video*"))
    for device in devices:
        if device in ["/dev/video0", "/dev/video1"]:
            continue

        temp_cap = cv2.VideoCapture(device)
        if not temp_cap.isOpened():
            continue

        ret, frame = temp_cap.read()
        temp_cap.release()

        if ret:
            height, width = frame.shape[:2]
            if width >= min_width and height >= min_height:
                logger.info(f"✅ Found HDMI capture card: {device} ({width}x{height})")
                return device
            else:
                logger.info(f"⚠ Ignoring {device}: Low-res ({width}x{height})")

    logger.warning("❌ No HDMI capture card found.")
    return None

def set_video_status(online: bool):
    global is_online
    if is_online != online:
        status = "online" if online else "offline"
        try:
            requests.post(f"{SERVER}/videoStatus", json={"status": status}, timeout=5)
            logger.info(f"📡 Video status set to: {status}")
        except Exception as e:
            logger.error(f"❌ Failed to send video status: {e}")
        is_online = online

def capture_frame():
    global cap
    try:
        if cap is None or not cap.isOpened():
            return None
        ret, frame = cap.read()
        if not ret:
            return None
        frame = cv2.resize(frame, (1920, 1080))
        frame = cv2.cvtColor(frame, cv2.COLOR_BGR2RGB)
        pil_img = Image.fromarray(frame)
        img_bytes_io = io.BytesIO()
        pil_img.save(img_bytes_io, format="JPEG", quality = 25)
        return img_bytes_io.getvalue()
    except Exception as e:
        logger.error(f"❌ Error during frame capture: {e}")
        return None

def upload_image(image_bytes):
    try:
        response = requests.post(
            f"{SERVER}/uploadImage",
            files={"image": ("frame.jpg", image_bytes, "image/jpeg")},
            timeout=30
        )
        if response.ok:
            logger.info("✅ Image uploaded")
        else:
            logger.warning(f"❌ Upload failed: {response.status_code}")
    except Exception as e:
        logger.error(f"❌ Exception in upload: {e}")

def main_loop():
    global current_device, cap

    logger.info("🚀 Starting capture loop")
    while True:
        if cap is None or not cap.isOpened():
            # Attempt to find a working video device
            current_device = find_capture_device()
            if current_device:
                cap = cv2.VideoCapture(current_device)
                cap.set(cv2.CAP_PROP_FRAME_WIDTH,1920)
                cap.set(cv2.CAP_PROP_FRAME_HEIGHT,1080)
                logger.info(f"📷 Using device: {current_device}")
                set_video_status(True)
            else:
                set_video_status(False)
                logger.warning("⚠ No working video device found. Retrying in 3s.")
                time.sleep(3)
                continue

        try:
            res = requests.get(f"{SERVER}/shouldCaptureOnce", timeout=5)
            if res.ok and res.json().get("capture"):
                logger.info("📸 Capture triggered")
                img = capture_frame()
                if img:
                    logger.info(f"📦 Image size: {len(img)/1024:.1f} KB")
                    upload_image(img)
                else:
                    logger.warning("⚠ Empty image. Releasing device.")
                    cap.release()
                    cap = None
                    set_video_status(False)
            time.sleep(0.5)
        except Exception as e:
            logger.error(f"⚠ Network/server error: {e}")
            time.sleep(2)

if __name__ == "__main__":
    main_loop()