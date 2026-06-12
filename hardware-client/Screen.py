import time
import requests
import cv2
from PIL import Image
import io
import logging
from logging.handlers import RotatingFileHandler

SERVER = "http://192.168.0.100:8000"
LOG_FILE = "client.log"

# Setup rotating logs
logger = logging.getLogger("VideoCaptureClient")
logger.setLevel(logging.INFO)
handler = RotatingFileHandler(LOG_FILE, maxBytes=1024 * 1024, backupCount=3)
formatter = logging.Formatter('%(asctime)s %(levelname)s: %(message)s')
handler.setFormatter(formatter)
logger.addHandler(handler)

current_device_index = None
cap = None
is_online = False

def list_available_devices(min_width=640, min_height=480):
    print("Scanning for video devices...\n")
    available = []
    for i in range(10):
        temp_cap = cv2.VideoCapture(i, cv2.CAP_DSHOW)
        if not temp_cap.isOpened():
            continue
        ret, frame = temp_cap.read()
        temp_cap.release()
        if ret:
            height, width = frame.shape[:2]
            if width >= min_width and height >= min_height:
                logger.info(f"Found device index {i} ({width}x{height})")
                print(f"[{i}] {width}x{height}")
                available.append(i)
    if not available:
        print("No video devices found.")
    return available

def select_device():
    available = list_available_devices()
    if not available:
        logger.error("No video devices available.")
        exit(1)
    while True:
        try:
            choice = int(input("\nSelect device index to use: "))
            if choice in available:
                return choice
            else:
                print("Invalid choice. Please select from listed indices.")
        except ValueError:
            print("Please enter a valid integer.")

def set_video_status(online: bool):
    global is_online
    if is_online != online:
        status = "online" if online else "offline"
        try:
            requests.post(f"{SERVER}/videoStatus", json={"status": status}, timeout=5)
            logger.info(f"Video status set to: {status}")
        except Exception as e:
            logger.error(f"Failed to send video status: {e}")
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
        pil_img.save(img_bytes_io, format="JPEG", quality=25)
        return img_bytes_io.getvalue()
    except Exception as e:
        logger.error(f"Error during frame capture: {e}")
        return None

def upload_image(image_bytes):
    try:
        response = requests.post(
            f"{SERVER}/uploadImage",
            files={"image": ("frame.jpg", image_bytes, "image/jpeg")},
            timeout=30
        )
        if response.ok:
            logger.info("Image uploaded")
        else:
            logger.warning(f"Upload failed: {response.status_code}")
    except Exception as e:
        logger.error(f"Exception in upload: {e}")

def main_loop():
    global current_device_index, cap
    print("Starting video capture client...\n")
    current_device_index = select_device()
    cap = cv2.VideoCapture(current_device_index, cv2.CAP_DSHOW)
    cap.set(cv2.CAP_PROP_FRAME_WIDTH, 1920)
    cap.set(cv2.CAP_PROP_FRAME_HEIGHT, 1080)
    logger.info(f"Using device index: {current_device_index}")
    set_video_status(True)

    while True:
        try:
            res = requests.get(f"{SERVER}/shouldCaptureOnce", timeout=5)
            if res.ok and res.json().get("capture"):
                logger.info("Capture triggered")
                img = capture_frame()
                if img:
                    logger.info(f"Image size: {len(img)/1024:.1f} KB")
                    upload_image(img)
                else:
                    logger.warning("Empty image.")
            time.sleep(0.5)
        except Exception as e:
            logger.error(f"Network/server error: {e}")
            time.sleep(2)

if __name__ == "__main__":
    main_loop()
