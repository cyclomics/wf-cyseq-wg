/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    WORKFLOWS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/
workflow estimate_cnv_tf {
    take:
        dedup_bam

    main:
        FilterConsensusCNV(dedup_bam)
        ReadCounter(FilterConsensusCNV.out)
        IchorCNA(ReadCounter.out)

    emit:
        IchorCNA.out
}

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    PROCESSES
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/
process FilterConsensusCNV {
    container params.containers.samtools
    cpus 1
    memory 1.GB

    input:
        tuple val(sample_id), val(file_id), path(bam)

    output:
        tuple val(sample_id), val(file_id), path("${file_id}.filtered.bam"), path("${file_id}.filtered.bam.bai")

    script:
        """
        samtools view -b -q 20 -f 64 -F 3844 $bam > ${file_id}.filtered.bam
        samtools index ${file_id}.filtered.bam
        """
}

process ReadCounter {
    container params.containers.ichorcna
    cpus 4
    memory { 20.GB * task.attempt }
    errorStrategy { task.exitStatus in [137, 140] ? 'retry' : 'finish' }
    maxRetries 3

    input:
        tuple val(sample_id), val(file_id), path(bam), path(bai)
    
    output:
        tuple val(sample_id), val(file_id), path("${file_id}_readcounter.wig") 

    script:
        """
        readCounter --window 1000000 --quality 20 \\
        --chromosome "chr1,chr2,chr3,chr4,chr5,chr6,chr7,chr8,chr9,chr10,chr11,chr12,chr13,chr14,chr15,chr16,chr17,chr18,chr19,chr20,chr21,chr22,chrX,chrY" \\
        ${bam} > ${file_id}_readcounter.wig;
        """
}

process IchorCNA {
    container params.containers.ichorcna
    cpus 4
    memory { 20.GB * task.attempt }
    errorStrategy { task.exitStatus in [137, 140] ? 'retry' : 'finish' }
    maxRetries 3

    input:
        tuple val(sample_id), val(file_id), path(rcwig)
    
    output:
        tuple val(sample_id), val(file_id), path("${file_id}_ichorCNA_output") 

    script:
        """
        Rscript /opt/ichorCNA/scripts/runIchorCNA.R --id tumor_sample \\
        --WIG ${rcwig} --ploidy "c(2)" --normal "c(0.5,0.6,0.7,0.8,0.9,0.95,0.99)" --maxCN 5 \\
        --gcWig /opt/ichorCNA/inst/extdata/gc_hg38_1000kb.wig \\
        --mapWig /opt/ichorCNA/inst/extdata/map_hg38_1000kb.wig \\
        --centromere /opt/ichorCNA/inst/extdata/GRCh38.GCA_000001405.2_centromere_acen.txt \\
        --includeHOMD False --chrs "c(1:22, \\"X\\")" --chrTrain "c(1:22)" --genomeBuild hg38 \\
        --estimateNormal True --estimatePloidy True --estimateScPrevalence True \\
        --libdir "/opt/ichorCNA" \\
        --scStates "c(1,3)" --txnE 0.9999 --txnStrength 10000 --outDir ${file_id}_ichorCNA_output
        """
}