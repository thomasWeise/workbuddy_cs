#!/usr/bin/env python3
"""OpenCV 5 compatibility helpers for opencv-mcp-server.

OpenCV 5 removed the Darknet and Caffe importers.  This module loads the
ONNX versions of YOLOv3 and YuNet with cv2.dnn.readNet / cv2.FaceDetectorYN
and returns data in the shape expected by the existing MCP tools.
"""

from __future__ import annotations

import os
from typing import Any

import cv2
import numpy as np

YOLO_ONNX_NAME = "yolov3-10.onnx"
YUNET_ONNX_NAME = "face_detection_yunet_2023mar.onnx"
YOLO_INPUT = "input_1"
YOLO_SHAPE_INPUT = "image_shape"


def model_dir() -> str:
    return os.environ.get("OPENCV_DNN_MODELS_DIR", "models")


def yolo_onnx_path() -> str:
    return os.path.join(model_dir(), YOLO_ONNX_NAME)


def yunet_onnx_path() -> str:
    return os.path.join(model_dir(), YUNET_ONNX_NAME)


def load_yolo_onnx(model_path: str | None = None):
    """Load the ONNX YOLOv3 network; OpenCV 5 supports ONNX, not Darknet."""
    path = model_path or yolo_onnx_path()
    if not os.path.exists(path):
        raise FileNotFoundError(f"YOLO ONNX model not found: {path}")
    net = cv2.dnn.readNet(path)
    if net.empty():
        raise RuntimeError(f"OpenCV could not load YOLO ONNX model: {path}")
    return net


def yolo_onnx_detections(
    net,
    image: np.ndarray,
    width: int,
    height: int,
    confidence_threshold: float,
    nms_threshold: float,
):
    """Run YOLOv3 ONNX inference.

    The ONNX Model Zoo graph takes two inputs and emits three outputs:
    ``boxes`` [1, N, 4] in input-image coordinates (x1, y1, x2, y2),
    ``scores`` [1, 80, N], and ``indices`` [K, 3] with
    (batch, class_id, candidate).  Returns boxes/confidences/class_ids in the
    top-left (x, y, w, h) format used by the original Darknet code path.
    """
    orig_h, orig_w = image.shape[:2]
    del nms_threshold  # NMS is applied by the calling tool, as before.
    blob = cv2.dnn.blobFromImage(
        image, 1 / 255.0, (width, height), swapRB=True, crop=False
    )
    net.setInput(blob, YOLO_INPUT)
    net.setInput(np.array([[width, height]], dtype=np.float32), YOLO_SHAPE_INPUT)
    boxes_out, scores_out, indices_out = net.forward(
        net.getUnconnectedOutLayersNames()
    )
    indices_out = np.asarray(indices_out).reshape(-1, 3)

    boxes: list[list[int]] = []
    confidences: list[float] = []
    class_ids: list[int] = []
    for row in indices_out:
        class_id = int(row[1])
        candidate = int(row[2])
        confidence = float(scores_out[0, class_id, candidate])
        if confidence < confidence_threshold:
            continue
        x1, y1, x2, y2 = boxes_out[0, candidate]
        x = int(x1 * orig_w / width)
        y = int(y1 * orig_h / height)
        w = int((x2 - x1) * orig_w / width)
        h = int((y2 - y1) * orig_h / height)
        boxes.append([max(0, x), max(0, y), max(0, w), max(0, h)])
        confidences.append(confidence)
        class_ids.append(class_id)

    return boxes, confidences, class_ids


def load_face_detector_yunet(
    model_path: str | None = None,
    confidence_threshold: float = 0.5,
    nms_threshold: float = 0.3,
    image_size: tuple[int, int] = (320, 320),
):
    """Create an OpenCV 5 YuNet face detector from its ONNX model."""
    path = model_path or yunet_onnx_path()
    if not os.path.exists(path):
        raise FileNotFoundError(f"YuNet ONNX model not found: {path}")
    return cv2.FaceDetectorYN.create(
        path,
        "",
        image_size,
        float(confidence_threshold),
        float(nms_threshold),
        5000,
    )


def detect_faces_yunet(
    detector,
    image: np.ndarray,
) -> list[dict[str, Any]]:
    """Run YuNet and convert its 15-value rows to MCP face dictionaries."""
    h, w = image.shape[:2]
    detector.setInputSize((w, h))
    _, rows = detector.detect(image)
    faces: list[dict[str, Any]] = []
    if rows is None:
        return faces
    for index, row in enumerate(np.asarray(rows).reshape(-1, 15)):
        x, y, fw, fh = (round(float(v)) for v in row[:4])
        faces.append(
            {
                "index": index,
                "x": max(0, x),
                "y": max(0, y),
                "width": max(0, fw),
                "height": max(0, fh),
                "confidence": float(row[14]),
            }
        )
    return faces
