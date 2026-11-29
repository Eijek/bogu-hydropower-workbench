import AppKit
import SceneKit
import SwiftUI

/// 在尺寸变为有效值时回调的 SCNView。
/// SwiftUI 首次调用 updateNSView 时视图 bounds 常为 0×0，此时按 bounds 计算相机距离会得到 inf。
/// 改为在本视图真正完成布局后触发取景，保证拿到有效尺寸。
final class AutoFramingSCNView: SCNView {
    var onLayout: ((CGSize) -> Void)?
    private var lastReported: CGSize = .zero

    override func layout() {
        super.layout()
        let size = bounds.size
        guard size.width > 0, size.height > 0, size != lastReported else { return }
        lastReported = size
        onLayout?(size)
    }
}

/// 在部件检查卡中展示可自动缓慢旋转的真实 3D 模型（SceneKit）。
/// 直接解析二进制 .stl 生成几何体，相机自动取景，背景透明以融入卡片。
struct RotatingModelView: NSViewRepresentable {
    /// 资源名（不含扩展名），例如 "model-guide-vane"。
    let resource: String
    var ext: String = "stl"
    /// 旋转一周所需秒数，值越大越慢。
    var secondsPerRotation: Double = 16
    /// 为 false 时模型静止，仅保持一个固定朝向。
    var rotates: Bool = true
    /// 绕竖直轴的初始朝向（弧度）。静止时即最终朝向，自转时为起始相位。
    var yaw: Double = 0.6
    /// 前后俯仰（弧度）。给一点俯仰角，叶片大面才不是完全侧对镜头。
    var pitch: Double = 0

    final class Coordinator {
        var currentResource: String?
        var lastSize: NSSize = .zero
        var modelContainer: SCNNode?
        var modelNode: SCNNode?
        /// 静止模型的顶点（已按包围盒中心平移），用于精确取景。
        var points: [SIMD3<Float>] = []
        weak var camera: SCNNode?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> SCNView {
        let view = AutoFramingSCNView(frame: .zero)
        view.allowsCameraControl = false
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.isJitteringEnabled = true

        let scene = SCNScene()
        scene.background.contents = NSColor.clear
        view.scene = scene

        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 360
        ambient.light?.color = NSColor(white: 0.95, alpha: 1)
        scene.rootNode.addChildNode(ambient)

        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = 760
        key.light?.color = NSColor.white
        key.position = SCNVector3Make(6, 9, 7)
        scene.rootNode.addChildNode(key)

        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light?.type = .directional
        fill.light?.intensity = 300
        fill.light?.color = NSColor(calibratedRed: 0.45, green: 0.65, blue: 1, alpha: 1)
        fill.position = SCNVector3Make(-7, -3, -5)
        scene.rootNode.addChildNode(fill)

        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.zNear = 0.01
        camera.camera?.zFar = 5000
        camera.camera?.fieldOfView = 42
        // 固定按竖直方向解释 fieldOfView，取景计算才有确定基准
        camera.camera?.projectionDirection = .vertical
        scene.rootNode.addChildNode(camera)
        view.pointOfView = camera
        context.coordinator.camera = camera

        // 布局完成、尺寸有效后重新取景（首次 updateNSView 时 bounds 仍为 0×0）
        view.onLayout = { [weak view] _ in
            guard let view else { return }
            self.frameCamera(view: view, coordinator: context.coordinator)
        }

        return view
    }

    func updateNSView(_ view: SCNView, context: Context) {
        guard let scene = view.scene else { return }
        let bounds = view.bounds.size
        let resourceChanged = context.coordinator.currentResource != resource
        if resourceChanged {
            context.coordinator.currentResource = resource
            loadModel(into: scene, coordinator: context.coordinator)
        }
        if resourceChanged || (bounds.width > 0 && bounds.height > 0 && context.coordinator.lastSize != bounds) {
            context.coordinator.lastSize = bounds
            frameCamera(view: view, coordinator: context.coordinator)
        }
    }

    // MARK: - 模型加载

    private func loadModel(into scene: SCNScene, coordinator: Coordinator) {
        coordinator.modelContainer?.removeFromParentNode()
        coordinator.modelContainer = nil
        coordinator.modelNode = nil

        guard let url = Bundle.main.url(forResource: resource, withExtension: ext, subdirectory: "models")
            ?? Bundle.main.url(forResource: resource, withExtension: ext),
              let geometry = Self.loadBinarySTLGeometry(from: url) else {
            return
        }

        let node = SCNNode(geometry: geometry)
        Self.applyMetalMaterial(to: node)

        let (bbMin, bbMax) = node.boundingBox
        let center = SCNVector3Make(
            (bbMin.x + bbMax.x) / 2, (bbMin.y + bbMax.y) / 2, (bbMin.z + bbMax.z) / 2)
        // 先让几何体中心落在原点，再在外面套一层做俯仰、一层做偏航/自转，
        // 两层都绕同一个模型中心旋转，倾斜后模型不会跑偏。
        let pose = SCNNode()
        pose.addChildNode(node)
        node.position = SCNVector3Make(-center.x, -center.y, -center.z)
        pose.eulerAngles.x = CGFloat(pitch)

        let container = SCNNode()
        container.addChildNode(pose)
        container.eulerAngles.y = CGFloat(yaw)
        scene.rootNode.addChildNode(container)

        if rotates {
            container.runAction(.repeatForever(
                .rotateBy(x: 0, y: .pi * 2, z: 0, duration: secondsPerRotation)))
        } else {
            coordinator.points = Self.points(from: geometry, offsetBy: center)
        }
        coordinator.modelContainer = container
        coordinator.modelNode = node
    }

    /// 取出几何体顶点并按模型中心平移，用于静止模型按真实轮廓取景。
    private static func points(from geometry: SCNGeometry, offsetBy center: SCNVector3) -> [SIMD3<Float>] {
        guard let source = geometry.sources(for: .vertex).first else { return [] }
        let data = source.data
        var points = [SIMD3<Float>]()
        points.reserveCapacity(source.vectorCount)
        data.withUnsafeBytes { raw in
            for i in 0..<source.vectorCount {
                let base = source.dataOffset + i * source.dataStride
                let cx = Float(center.x), cy = Float(center.y), cz = Float(center.z)
                points.append(SIMD3<Float>(
                    raw.loadUnaligned(fromByteOffset: base, as: Float.self) - cx,
                    raw.loadUnaligned(fromByteOffset: base + 4, as: Float.self) - cy,
                    raw.loadUnaligned(fromByteOffset: base + 8, as: Float.self) - cz))
            }
        }
        return points
    }

    /// 解析二进制 STL（80 字节头 + uint32 三角数 + 每三角 50 字节）为 SCNGeometry。
    /// 三角面步长 50 字节不是 4 的倍数，跨面读取会错位，必须用 loadUnaligned（对齐安全）。
    static func loadBinarySTLGeometry(from url: URL) -> SCNGeometry? {
        guard let data = try? Data(contentsOf: url), data.count >= 84 else { return nil }
        let triangleCount = Int(data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 80, as: UInt32.self) })
        guard triangleCount > 0, data.count >= 84 + triangleCount * 50 else { return nil }

        var vertices = [Float]()
        var normals = [Float]()
        vertices.reserveCapacity(triangleCount * 9)
        normals.reserveCapacity(triangleCount * 9)

        data.withUnsafeBytes { raw in
            for i in 0..<triangleCount {
                let base = 84 + i * 50
                let nx = raw.loadUnaligned(fromByteOffset: base, as: Float.self)
                let ny = raw.loadUnaligned(fromByteOffset: base + 4, as: Float.self)
                let nz = raw.loadUnaligned(fromByteOffset: base + 8, as: Float.self)
                for _ in 0..<3 {
                    normals.append(nx); normals.append(ny); normals.append(nz)
                }
                for j in 3..<12 {
                    vertices.append(raw.loadUnaligned(fromByteOffset: base + j * 4, as: Float.self))
                }
            }
        }

        let vertexData = vertices.withUnsafeBufferPointer { Data(buffer: $0) }
        let normalData = normals.withUnsafeBufferPointer { Data(buffer: $0) }
        let vectorCount = triangleCount * 3
        let stride = 12 // 3 * MemoryLayout<Float>.stride

        let vertexSource = SCNGeometrySource(
            data: vertexData, semantic: .vertex, vectorCount: vectorCount,
            usesFloatComponents: true, componentsPerVector: 3,
            bytesPerComponent: 4, dataOffset: 0, dataStride: stride)
        let normalSource = SCNGeometrySource(
            data: normalData, semantic: .normal, vectorCount: vectorCount,
            usesFloatComponents: true, componentsPerVector: 3,
            bytesPerComponent: 4, dataOffset: 0, dataStride: stride)
        // 显式顺序索引（0,1,2...），避免依赖 data:nil 的自动生成行为
        var indices = [UInt32](repeating: 0, count: vectorCount)
        for i in 0..<vectorCount { indices[i] = UInt32(i) }
        let indexData = indices.withUnsafeBufferPointer { Data(buffer: $0) }
        let element = SCNGeometryElement(
            data: indexData, primitiveType: .triangles,
            primitiveCount: triangleCount, bytesPerIndex: MemoryLayout<UInt32>.size)
        return SCNGeometry(sources: [vertexSource, normalSource], elements: [element])
    }

    static func applyMetalMaterial(to node: SCNNode) {
        guard let geometry = node.geometry else { return }
        let material = SCNMaterial()
        material.diffuse.contents = NSColor(calibratedRed: 0.74, green: 0.78, blue: 0.84, alpha: 1)
        material.metalness.contents = 1.0
        material.roughness.contents = 0.32
        material.isDoubleSided = true
        geometry.materials = [material]
    }

    // MARK: - 相机取景

    private func frameCamera(view: SCNView, coordinator: Coordinator) {
        guard let camera = coordinator.camera,
              let model = coordinator.modelNode else {
            return
        }
        let bounds = view.bounds.size
        guard bounds.width > 0, bounds.height > 0 else { return }

        let tilt = 8.0 * Double.pi / 180          // 相机俯角，带一点立体感
        let tanV = tan(Double(camera.camera?.fieldOfView ?? 42) * Double.pi / 180 / 2)
        let tanH = tanV * Double(bounds.width / bounds.height)

        let distance: Double
        if rotates || coordinator.points.isEmpty {
            distance = sweepDistance(model: model, tanV: tanV, tanH: tanH, tilt: tilt)
        } else {
            distance = poseDistance(points: coordinator.points, tanV: tanV, tanH: tanH, tilt: tilt)
        }
        guard distance > 0, distance.isFinite else { return }

        camera.position = SCNVector3(Float(0), Float(distance * tan(tilt)), Float(distance))
        camera.look(at: SCNVector3Zero)
    }

    /// 自转模型：包围盒绕 Y 轴扫过的回转体取景。
    private func sweepDistance(model: SCNNode, tanV: Double, tanH: Double, tilt: Double) -> Double {
        let (bbMin, bbMax) = model.boundingBox
        let halfX = Double(bbMax.x - bbMin.x) / 2
        let halfY = Double(bbMax.y - bbMin.y) / 2
        let halfZ = Double(bbMax.z - bbMin.z) / 2
        guard halfX > 0 || halfY > 0 || halfZ > 0 else { return 0 }

        // 模型绕 Y 轴自转，水平方向的扫掠半径取 X/Z 合成，竖直半高恒为 halfY。
        // 只按最大半径做球形取景会在宽视口下留出大片空白，导致模型看起来很小。
        let sweepRadius = (halfX * halfX + halfZ * halfZ).squareRoot()

        // 透视投影下，靠近相机的轮廓顶点投影会被放大，按"正交"距离算会溢出视口。
        // 半径 R 的圆在距离 d 处的最大投影张角为 asin(R/d)，故 d = R / sin(半视角)。
        let distanceForWidth = sweepRadius / sin(atan(tanH))
        // 俯视会把水平半径投影到竖直方向，需计入，否则自转时顶部会被裁切
        let verticalNeeded = halfY * cos(tilt) + sweepRadius * sin(tilt)
        let distanceForHeight = verticalNeeded / sin(atan(tanV))
        return Swift.max(distanceForWidth, distanceForHeight) * 1.12
    }

    /// 静止模型：按当前偏航/俯仰逐顶点求"刚好收进视口"的距离。
    /// 包围盒取景会把导叶这类细长件的空白也算进去，模型显得又小又偏。
    private func poseDistance(points: [SIMD3<Float>], tanV: Double, tanH: Double, tilt: Double) -> Double {
        let cy = cos(yaw), sy = sin(yaw), cp = cos(pitch), sp = sin(pitch)
        // 相机在 (0, d·tanTilt, d)，光轴单位向量 f 与像面上方向 u
        let k = (1 + tan(tilt) * tan(tilt)).squareRoot()
        let f = SIMD3<Double>(0, -sin(tilt), -cos(tilt))
        let u = SIMD3<Double>(0, cos(tilt), -sin(tilt))

        var needed = 0.0
        for point in points {
            let x = Double(point.x), y = Double(point.y), z = Double(point.z)
            // 先偏航（绕 Y），再俯仰（绕 X），与节点层级顺序一致
            let x1 = x * cy + z * sy
            let z1 = -x * sy + z * cy
            let y2 = y * cp - z1 * sp
            let z2 = y * sp + z1 * cp
            let p = SIMD3<Double>(x1, y2, z2)
            let depthOffset = p.x * f.x + p.y * f.y + p.z * f.z
            let up = p.x * u.x + p.y * u.y + p.z * u.z
            // 视线深度 depth = depthOffset + d·k，需满足 |x| ≤ depth·tanH、|up| ≤ depth·tanV
            let forWidth = (abs(x1) / tanH - depthOffset) / k
            let forHeight = (abs(up) / tanV - depthOffset) / k
            needed = Swift.max(needed, Swift.max(forWidth, forHeight))
        }
        return needed * 1.12
    }
}
