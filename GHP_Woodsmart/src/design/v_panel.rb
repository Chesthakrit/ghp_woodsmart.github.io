module GHP_Woodsmart
  module Design
    
    # ฟังก์ชันเรียกใช้งานเครื่องมือ
    def self.create_v_panel
      Sketchup.active_model.select_tool(VPanelTool.new)
    end

    class VPanelTool
      def activate
        @model = Sketchup.active_model
        @ip = Sketchup::InputPoint.new
        
        # กำหนดขนาดแผ่นไม้
        @width = 18.mm   # แกน X (ความหนา)
        @depth = 500.mm  # แกน Y (ความลึก)
        @height = 800.mm # แกน Z (ความสูง)
        
        calculate_planes
        
        Sketchup.status_text = "Click to place V-Panel (18x500x800mm)"
      end

      def deactivate(view)
        view.invalidate
      end

      def calculate_planes
        @ps_panel_l = 0.0
        @ps_panel_r = @ps_panel_l + @width
        @ps_panel_bt = 0.0
        @ps_panel_t = @ps_panel_bt + @height
        @ps_panel_f = 0.0
        @ps_panel_b = @ps_panel_f + @depth
      end

      def onMouseMove(flags, x, y, view)
        # อัปเดตตำแหน่งเมาส์
        @ip.pick(view, x, y)
        view.invalidate
      end

      def onLButtonDown(flags, x, y, view)
        return unless @ip.valid?
        
        # สร้างชิ้นงานจริงเมื่อคลิก
        create_geometry(@ip.position)
        
        # ออกจากเครื่องมือหลังจากวางเสร็จ
        @model.select_tool(nil)
      end

      def draw(view)
        return unless @ip.valid?
        
        # คำนวณจุด Origin ของกล่อง โดยอ้างอิงจากจุดเมาส์
        # โจทย์: มุมขวาล่างด้านหน้า (Right-Front-Bottom) ติดที่ปลายเมาส์
        # Right = X Max (@width)
        # Front = Y Min (0)
        # Bottom = Z Min (0)
        # ดังนั้นจุดเมาส์อยู่ที่ตำแหน่ง (@width, 0, 0) ของกล่อง
        # ต้องถอย Origin กลับไปที่ (-@width, 0, 0)
        
        mouse_pt = @ip.position
        origin = mouse_pt.offset(Geom::Vector3d.new(-@width, 0, 0))
        
        # วาดเส้นพรีวิว (Wireframe)
        draw_preview(view, origin)
      end

      def draw_preview(view, origin)
        # คำนวณจุดมุมทั้ง 8 ของกล่อง
        pts = [
          [0,0,0], [@width,0,0], [@width,@depth,0], [0,@depth,0], # ล่าง
          [0,0,@height], [@width,0,@height], [@width,@depth,@height], [0,@depth,@height] # บน
        ].map { |p| origin.offset(Geom::Vector3d.new(p[0], p[1], p[2])) }
        
        view.drawing_color = "red"
        view.line_width = 2
        
        # วาดเส้นขอบล่าง
        view.draw(GL_LINE_LOOP, pts[0], pts[1], pts[2], pts[3])
        # วาดเส้นขอบบน
        view.draw(GL_LINE_LOOP, pts[4], pts[5], pts[6], pts[7])
        # วาดเส้นเสาตั้ง
        view.draw(GL_LINES, pts[0], pts[4], pts[1], pts[5], pts[2], pts[6], pts[3], pts[7])
      end

      def create_geometry(pt)
        @model.start_operation("Create V-Panel", true)
        
        group = @model.active_entities.add_group
        group.name = "V-Panel"
        
        # วาดที่จุดกำเนิด Local (0,0,0) เพื่อให้ PointerTool คำนวณพิกัดได้ถูกต้อง
        origin = Geom::Point3d.new(0, 0, 0)
        
        # สร้าง Face ฐานล่าง
        face = group.entities.add_face(
          origin,
          origin.offset([@width, 0, 0]),
          origin.offset([@width, @depth, 0]),
          origin.offset([0, @depth, 0])
        )
        
        # ดึงขึ้น (PushPull) ให้มีความสูง
        face.reverse! if face.normal.z < 0 # กลับด้านถ้า Normal ชี้ลง
        face.pushpull(@height)
        
        # ย้าย Group ไปยังตำแหน่งเมาส์ (โดยให้มุมขวาล่างอยู่ที่ pt)
        # เวกเตอร์ย้ายจาก (@width, 0, 0) ไปยัง pt
        tr = Geom::Transformation.translation(pt - Geom::Point3d.new(@width, 0, 0))
        group.transform!(tr)
        
        # บันทึก Attribute พื้นฐาน
        if defined?(GHP_Woodsmart::Utils::Attributes)
          GHP_Woodsmart::Utils::Attributes.set_part_data(group, {
            :part_name => "V-Panel",
            :width => @width,
            :height => @height,
            :depth => @depth,
            :thickness => @width,
            :ps_panel_l => @ps_panel_l,
            :ps_panel_r => @ps_panel_r,
            :ps_panel_t => @ps_panel_t,
            :ps_panel_bt => @ps_panel_bt,
            :ps_panel_f => @ps_panel_f,
            :ps_panel_b => @ps_panel_b
          })
        end

        @model.commit_operation
      end

    end
    
  end
end