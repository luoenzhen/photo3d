import SceneKit
import SwiftUI

/// One finger rotates, two fingers move, pinch zooms.
struct ModelView: UIViewRepresentable {
    let file: URL?
    let resetCount: Int

    final class Coordinator {
        let camera = SCNNode()
        var resetCount = 0
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = .secondarySystemBackground
        view.antialiasingMode = .multisampling4X
        view.autoenablesDefaultLighting = true
        view.allowsCameraControl = true
        view.defaultCameraController.interactionMode = .orbitTurntable

        let scene = SCNScene()
        scene.rootNode.addChildNode(centred(loadModel()))
        let camera = context.coordinator.camera
        camera.camera = SCNCamera()
        camera.camera?.zNear = 0.01
        scene.rootNode.addChildNode(camera)
        view.scene = scene
        context.coordinator.resetCount = resetCount
        resetCamera(view, camera)
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        guard context.coordinator.resetCount != resetCount else { return }
        context.coordinator.resetCount = resetCount
        resetCamera(view, context.coordinator.camera)
    }

    private func resetCamera(_ view: SCNView, _ camera: SCNNode) {
        view.defaultCameraController.stopInertia()
        camera.position = SCNVector3(0, 0.6, 3.6)
        camera.look(at: SCNVector3(0, 0, 0))
        view.pointOfView = camera
        view.defaultCameraController.target = SCNVector3(0, 0, 0)
    }

    private func loadModel() -> SCNNode {
        let node = SCNNode()
        if let file, let scene = try? SCNScene(url: file) {
            for child in scene.rootNode.childNodes { node.addChildNode(child) }
        } else {
            node.addChildNode(sampleMug())
        }
        return node
    }

    /// Scales any model to a standard size and puts its middle at the origin.
    private func centred(_ model: SCNNode) -> SCNNode {
        let (low, high) = model.boundingBox
        let longest = max(high.x - low.x, high.y - low.y, high.z - low.z)
        guard longest > 0 else { return model }
        model.position = SCNVector3(-(low.x + high.x) / 2, -(low.y + high.y) / 2, -(low.z + high.z) / 2)
        let holder = SCNNode()
        holder.addChildNode(model)
        let scale = 2 / longest
        holder.scale = SCNVector3(scale, scale, scale)
        return holder
    }

    private func sampleMug() -> SCNNode {
        let glaze = SCNMaterial()
        glaze.diffuse.contents = UIColor.systemOrange
        let cup = SCNTube(innerRadius: 0.44, outerRadius: 0.5, height: 1.1)
        cup.radialSegmentCount = 96
        cup.materials = [glaze]
        let mug = SCNNode(geometry: cup)

        let base = SCNCylinder(radius: 0.48, height: 0.06)
        base.materials = [glaze]
        let baseNode = SCNNode(geometry: base)
        baseNode.position.y = -0.52
        mug.addChildNode(baseNode)

        let handle = SCNTorus(ringRadius: 0.22, pipeRadius: 0.06)
        handle.materials = [glaze]
        let handleNode = SCNNode(geometry: handle)
        handleNode.eulerAngles.x = .pi / 2
        handleNode.position.x = 0.66
        mug.addChildNode(handleNode)
        return mug
    }
}
