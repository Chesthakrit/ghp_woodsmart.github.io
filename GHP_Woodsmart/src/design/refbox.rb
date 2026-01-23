module GHP_Woodsmart
  module Design
    class Cabinet
      attr_reader :width, :height, :depth, :planes
      attr_reader :ps_l, :ps_r, :ps_t, :ps_bt, :ps_b, :ps_f

      def initialize(width, height, depth)
        @width = width
        @height = height
        @depth = depth
        
        # คำนวณระนาบ (Planes) ตาม Logic: กล่องโปร่งใส
        calculate_planes
      end

      def calculate_planes
        # สมมติจุดเริ่มต้น (Origin) คือ (0,0,0)
        # กำหนดค่าระนาบ (Coordinates)
        @ps_l = 0.0
        @ps_r = @ps_l + @width
        @ps_bt = 0.0
        @ps_t = @ps_bt + @height
        @ps_f = 0.0
        @ps_b = @ps_f + @depth

        # อัปเดต @planes (เผื่อใช้งานในอนาคต)
        @planes = {
          :left   => { :axis => 'x', :value => @ps_l },
          :right  => { :axis => 'x', :value => @ps_r },
          :bottom => { :axis => 'z', :value => @ps_bt },
          :top    => { :axis => 'z', :value => @ps_t },
          :front  => { :axis => 'y', :value => @ps_f },
          :back   => { :axis => 'y', :value => @ps_b }
        }
      end

      # สร้างเส้นประ (Construction Lines) เพื่อแสดงขอบเขตตู้
      def draw_wireframe(entities)
        # สร้าง Group สำหรับเส้นโครงร่าง
        group = entities.add_group
        group.name = "Ref Box"
        
        generate_geometry(group)

        return group
      end

      # เมธอดสำหรับแก้ไขขนาดตู้เดิม (Resize)
      def update_geometry(group)
        # ลบข้อมูลเดิมใน Group ทิ้งทั้งหมด
        group.entities.clear!
        # วาดใหม่ด้วยขนาดใหม่
        generate_geometry(group)
      end

      def generate_geometry(group)
        
        # บันทึกค่า Width, Height, Depth ลงใน Attribute ของ Group
        GHP_Woodsmart::Utils::Attributes.set_part_data(group, {
          :width => @width,
          :height => @height,
          :depth => @depth
        })

        # จุดยอดมุมทั้ง 8
        pt0 = [0, 0, 0]
        pt1 = [@width, 0, 0]
        pt2 = [@width, @depth, 0]
        pt3 = [0, @depth, 0]
        pt4 = [0, 0, @height]
        pt5 = [@width, 0, @height]
        pt6 = [@width, @depth, @height]
        pt7 = [0, @depth, @height]

        # วาดเส้นประ (Construction Lines)
        # ฐานล่าง
        group.entities.add_line(pt0, pt1)
        group.entities.add_line(pt1, pt2)
        group.entities.add_line(pt2, pt3)
        group.entities.add_line(pt3, pt0)

        # ฐานบน
        group.entities.add_line(pt4, pt5)
        group.entities.add_line(pt5, pt6)
        group.entities.add_line(pt6, pt7)
        group.entities.add_line(pt7, pt4)

        # เสาตั้ง
        group.entities.add_line(pt0, pt4)
        group.entities.add_line(pt1, pt5)
        group.entities.add_line(pt2, pt6)
        group.entities.add_line(pt3, pt7)
      end
    end
  end
end