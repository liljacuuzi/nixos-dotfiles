# Compatibility shim for GitHub Pages' jekyll 3.9.0 / liquid 4.0.3 / pathutil 0.16.2 on Ruby 3.2+
# 1) Object#tainted? was removed in Ruby 3.2 (needed by liquid 4.0.3).
# 2) Pathutil 0.16.2 forwards keyword hashes positionally to File.read/binread/readlines.

unless Object.method_defined?(:tainted?)
  class Object
    def tainted?
      false
    end

    def taint
      self
    end

    def untaint
      self
    end
  end
end

module JekyllPathutilRuby3Shim
  def read(*args, **kwd)
    kwd[:encoding] ||= encoding
    res = File.read(self, *args, **kwd)
    normalize[:read] ? res.encode(universal_newline: true) : res
  end

  def binread(*args, **kwd)
    kwd[:encoding] ||= encoding
    res = normalize[:read] ? File.binread(self, *args, **kwd) : File.read(self, *args, **kwd)
    normalize[:read] ? res.encode(universal_newline: true) : res
  end

  def readlines(*args, **kwd)
    kwd[:encoding] ||= encoding
    File.readlines(self, *args, **kwd)
  end
end

TracePoint.new(:end) do |tp|
  if tp.self.is_a?(Class) && tp.self.name == "Pathutil"
    tp.self.prepend(JekyllPathutilRuby3Shim)
    tp.disable
  end
end.enable
