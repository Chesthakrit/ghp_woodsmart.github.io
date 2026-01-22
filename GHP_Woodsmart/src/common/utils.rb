module GHP_Woodsmart
  module Utils
    def self.log(message)
      puts "[GHP Woodsmart] #{message}"
    end

    module Attributes
      DICT_NAME = 'GHP_Woodsmart_Data'

      # Sets data to an entity (Group or ComponentInstance/Definition)
      # @param entity [Sketchup::Entity]
      # @param data_hash [Hash]
      def self.set_part_data(entity, data_hash)
        return unless entity
        data_hash.each do |key, value|
          # Convert symbols to strings for storage if needed, but SketchUp handles basic types
          entity.set_attribute(DICT_NAME, key.to_s, value)
        end
      end

      # Gets all data from an entity
      # @param entity [Sketchup::Entity]
      # @return [Hash]
      def self.get_part_data(entity)
        return {} unless entity
        
        # Check if attribute dictionary exists
        return {} unless entity.attribute_dictionary(DICT_NAME)

        data = {}
        entity.attribute_dictionary(DICT_NAME).each do |key, value|
          data[key.to_sym] = value
        end
        data
      end

      # Clear specific data or all data
      def self.clear_part_data(entity)
        return unless entity
        dict = entity.attribute_dictionary(DICT_NAME)
        return unless dict
        entity.attribute_dictionaries.delete(DICT_NAME)
      end
    end
  end
end
