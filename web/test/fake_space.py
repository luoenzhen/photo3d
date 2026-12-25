"""A stand-in for the TRELLIS.2 Space with the same endpoints, so tests use no free time."""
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


def generate_glb(image, seed, resolution, guidance, decimation_target, texture_size, req: gr.Request):
    if req.headers.get("authorization") == "Bearer hf_usedUp00000000000000000000":
        raise gr.Error("You have exceeded your free GPU quota (240s requested vs. 60s left). <a href='https://hf.co'>Try again in 3:00:00</a>")
    assert req.session_hash in sessions, "start_session was not called"
    assert image.size == (512, 512) and seed > 0 and resolution == "1024"
    assert (guidance, decimation_target, texture_size) == (7.5, 300000, 2048)
    time.sleep(2)
    return SAMPLE


with gr.Blocks() as demo:
    prompt = gr.Image(label="Image Prompt", format="png", image_mode="RGBA", type="pil")
    settings = [
        gr.Slider(0, 2**31 - 1, label="Seed", value=0, step=1),
        gr.Radio(["512", "1024", "1536"], label="Resolution", value="1024"),
        gr.Slider(0, 10, label="Guidance Strength", value=7.5),
        gr.Slider(100000, 500000, label="Decimation Target", value=300000),
        gr.Slider(1024, 4096, label="Texture Size", value=2048),
    ]
    button = gr.Button("Generate GLB")
    download = gr.DownloadButton(label="Download GLB")
    demo.load(start_session)
    prompt.upload(preprocess_image, prompt, prompt)
    button.click(generate_glb, [prompt, *settings], download)

demo.launch(server_name="0.0.0.0", server_port=7861, allowed_paths=[os.path.dirname(SAMPLE)])
