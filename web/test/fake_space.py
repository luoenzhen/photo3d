"""A stand-in for the TRELLIS Space with the same endpoints, so tests use no free time."""
import os
import time

import gradio as gr
from PIL import Image

SAMPLE = os.path.join(os.path.dirname(__file__), "..", "src", "sample.glb")
sessions = set()


def start_session(req: gr.Request):
    sessions.add(req.session_hash)


def preprocess_image(image: Image.Image) -> Image.Image:
    return image.convert("RGBA").resize((512, 512))


def generate_and_extract_glb(image, multiimages, is_multiimage, seed, guidance, texture_size, req: gr.Request):
    token = req.headers.get("authorization")
    if token == "Bearer hf_usedUp00000000000000000000":
        raise gr.Error("You have exceeded your free ZeroGPU quota (180s requested vs. 60s left). <a href='https://hf.co'>Try again in 3:00:00</a>")
    if token == "Bearer hf_tooLong0000000000000000000":
        raise gr.Error("The requested GPU duration (360s) is larger than the maximum allowed. Subscribe to Hugging Face PRO")
    assert req.session_hash in sessions, "start_session was not called"
    assert image.size == (512, 512) and not multiimages and is_multiimage is False and seed > 0
    assert (guidance, texture_size) == (7.5, 1024)
    time.sleep(2)
    return {"mesh": 1}, None, SAMPLE, SAMPLE


with gr.Blocks() as demo:
    prompt = gr.Image(label="Image Prompt", format="png", image_mode="RGBA", type="pil")
    photos = gr.Gallery(label="Image Prompt", format="png", type="pil")
    is_multiimage = gr.State(False)
    result = gr.State()
    settings = [
        gr.Slider(0, 2**31 - 1, label="Seed", value=0, step=1),
        gr.Slider(0, 10, label="Guidance Strength", value=7.5),
        gr.Slider(512, 2048, label="Texture Size", value=1024),
    ]
    button = gr.Button("Generate & Extract GLB")
    video = gr.Video(label="Generated 3D Asset")
    model = gr.Model3D(label="Extracted GLB/Gaussian")
    download = gr.DownloadButton(label="Download GLB")
    demo.load(start_session)
    prompt.upload(preprocess_image, prompt, prompt)
    button.click(generate_and_extract_glb, [prompt, photos, is_multiimage, *settings], [result, video, model, download])

demo.launch(server_name="0.0.0.0", server_port=7861, allowed_paths=[os.path.dirname(SAMPLE)])
